using System.Security.Cryptography;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.AspNetCore.WebUtilities;
using AutoCompass.Identity.Mail;
using Microsoft.AspNetCore.DataProtection;

namespace AutoCompass.Identity;

public sealed class RegistrationService(
    UserManager<Account> users,
    IdentityDbContext database,
    IOptions<IdentityOptions> settings,
    IVerificationSender sender,
    IDataProtectionProvider protection,
    TimeProvider clock, bool queueOnly = false)
{
    private readonly IDataProtector _protector = protection.CreateProtector("AutoCompass.Identity.EmailChallenge.v1");

    public async Task RegisterAsync(string? email, string? password, CancellationToken cancellationToken)
    {
        if (!AccountErrors.ValidRegistration(email, password)) return;

        var account = new Account
        {
            Id = Guid.CreateVersion7(),
            UserName = email!.Trim(),
            Email = email!.Trim(),
            EmailConfirmed = false,
            CreatedAt = clock.GetUtcNow()
        };
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        IdentityResult created;
        try { created = await users.CreateAsync(account, password!); }
        catch (DbUpdateException error) when (error.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            database.ChangeTracker.Clear();
            return;
        }
        if (!created.Succeeded) return;

        var challenge = await CreateChallengeAsync(account, cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        await transaction.DisposeAsync();
        if (!queueOnly) await DeliverAsync(challenge, account.Email!, cancellationToken);
    }

    private async Task<EmailChallenge> CreateChallengeAsync(Account account, CancellationToken cancellationToken)
    {
        var raw = RandomNumberGenerator.GetBytes(32);
        var token = WebEncoders.Base64UrlEncode(raw);
        CryptographicOperations.ZeroMemory(raw);
        var hash = SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(token));
        var challenge = new EmailChallenge
        {
            Id = Guid.CreateVersion7(),
            AccountId = account.Id,
            TokenHash = hash,
            CreatedAt = clock.GetUtcNow(),
            ExpiresAt = clock.GetUtcNow().Add(settings.Value.EmailChallengeLifetime)
        };
        database.EmailChallenges.Add(challenge);
        challenge.ProtectedDeliveryPayload = System.Text.Encoding.UTF8.GetBytes(_protector.Protect(token));
        challenge.NextDeliveryAt = clock.GetUtcNow();
        await database.SaveChangesAsync(cancellationToken);
        return challenge;
    }

    private async Task DeliverAsync(EmailChallenge challenge, string email, CancellationToken cancellationToken)
    {
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        await LockAccountAsync(challenge.AccountId, cancellationToken);
        if (!await database.Users.AnyAsync(x => x.Id == challenge.AccountId && !x.EmailConfirmed, cancellationToken))
            return;
        await database.Entry(challenge).ReloadAsync(cancellationToken);
        if (challenge.ConsumedAt != null || challenge.SupersededAt != null || challenge.ExpiresAt <= clock.GetUtcNow() ||
            challenge.NextDeliveryAt > clock.GetUtcNow()) return;
        if (challenge.ProtectedDeliveryPayload is null || challenge.DeliveredAt is not null) return;
        challenge.DeliveryAttempts++;
        try
        {
            var token = _protector.Unprotect(System.Text.Encoding.UTF8.GetString(challenge.ProtectedDeliveryPayload));
            await sender.SendAsync(email, token, cancellationToken);
            challenge.DeliveredAt = clock.GetUtcNow();
            challenge.ExpiresAt = challenge.DeliveredAt.Value.Add(settings.Value.EmailChallengeLifetime);
            await database.EmailChallenges.Where(x => x.AccountId == challenge.AccountId &&
                x.Id != challenge.Id && x.SupersededAt == null && x.ConsumedAt == null &&
                (x.DeliveredAt != null || x.CreatedAt <= challenge.CreatedAt))
                .ExecuteUpdateAsync(u => u.SetProperty(x => x.SupersededAt, challenge.DeliveredAt)
                    .SetProperty(x => x.ProtectedDeliveryPayload, (byte[]?)null), cancellationToken);
            challenge.ProtectedDeliveryPayload = null;
            challenge.NextDeliveryAt = null;
        }
        catch (Exception ex) when (ex is HttpRequestException || ex is TaskCanceledException && !cancellationToken.IsCancellationRequested)
        {
            challenge.NextDeliveryAt = clock.GetUtcNow().Add(
                TimeSpan.FromSeconds(Math.Min(300, 1 << Math.Min(challenge.DeliveryAttempts, 8))));
        }
        await database.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);
    }

    private Task LockAccountAsync(Guid id, CancellationToken ct) =>
        database.Database.ExecuteSqlInterpolatedAsync($"SELECT 1 FROM \"Accounts\" WHERE \"Id\" = {id} FOR UPDATE", ct);

    private readonly IDataProtector _addresses = protection.CreateProtector("Identity.ResendAddress.v1");

    public Task EnqueueResendAsync(string email, CancellationToken ct)
    {
        var payload = _addresses.Protect(email.Trim());
        var expires = clock.GetUtcNow().Add(settings.Value.EmailChallengeLifetime);
        return database.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "ResendRequests" ("Id", "Payload", "ExpiresAt") VALUES ({Guid.CreateVersion7()}, {payload}, {expires})""", ct);
    }

    private async Task ProcessResendsAsync(CancellationToken ct)
    {
        for (var i = 0; i < 50; i++)
        {
            await using var tx = await database.Database.BeginTransactionAsync(ct);
            var rows = await database.Database.SqlQueryRaw<ResendRow>("""
                SELECT "Id", "Payload", "ExpiresAt" FROM "ResendRequests"
                ORDER BY "Id" LIMIT 1 FOR UPDATE SKIP LOCKED
                """).ToListAsync(ct);
            if (rows.Count == 0) return;
            var row = rows[0];
            if (row.ExpiresAt > clock.GetUtcNow())
            {
                string? email;
                try { email = _addresses.Unprotect(row.Payload); }
                catch (CryptographicException) { email = null; }
                if (email != null) await PrepareResendAsync(email, ct);
            }
            await database.Database.ExecuteSqlInterpolatedAsync(
                $"""DELETE FROM "ResendRequests" WHERE "Id" = {row.Id}""", ct);
            await tx.CommitAsync(ct);
        }
    }

    private sealed record ResendRow(Guid Id, string Payload, DateTimeOffset ExpiresAt);

    public async Task DispatchPendingAsync(CancellationToken cancellationToken)
    {
        await ProcessResendsAsync(cancellationToken);
        var now = clock.GetUtcNow();
        await database.EmailChallenges.Where(x => x.ExpiresAt <= now && x.ProtectedDeliveryPayload != null)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.ProtectedDeliveryPayload, (byte[]?)null), cancellationToken);
        var pending = await database.EmailChallenges
            .Include(x => x.Account)
            .Where(x => x.ProtectedDeliveryPayload != null && x.DeliveredAt == null &&
                        x.SupersededAt == null && x.ConsumedAt == null && x.ExpiresAt > now &&
                        (x.NextDeliveryAt == null || x.NextDeliveryAt <= now))
            .OrderBy(x => x.CreatedAt)
            .Take(50)
            .ToListAsync(cancellationToken);
        foreach (var challenge in pending)
            await DeliverAsync(challenge, challenge.Account.Email!, cancellationToken);
    }

    public async Task ResendAsync(string? email, CancellationToken cancellationToken)
    {
        if (!AccountErrors.ValidEmail(email)) return;
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        var challenge = await PrepareResendAsync(email, cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        await transaction.DisposeAsync();
        if (!queueOnly && challenge != null) await DeliverAsync(challenge, challenge.Account.Email!, cancellationToken);
    }

    private async Task<EmailChallenge?> PrepareResendAsync(string email, CancellationToken ct)
    {
        var account = await users.FindByEmailAsync(email.Trim());
        if (account is null) return null;
        await LockAccountAsync(account.Id, ct);
        await database.Entry(account).ReloadAsync(ct);
        return account.EmailConfirmed ? null : await CreateChallengeAsync(account, ct);
    }

    public async Task<bool> ConfirmAsync(string? email, string? token, CancellationToken cancellationToken)
    {
        if (!AccountErrors.ValidEmail(email) || !AccountErrors.ValidChallenge(token)) return false;
        var account = await users.FindByEmailAsync(email.Trim());
        if (account is null || account.EmailConfirmed) return false;
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        await LockAccountAsync(account.Id, cancellationToken);
        await database.Entry(account).ReloadAsync(cancellationToken);
        if (account.EmailConfirmed) return false;
        var hash = SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(token));
        var now = clock.GetUtcNow();
        var challenge = await database.EmailChallenges.SingleOrDefaultAsync(
            x => x.AccountId == account.Id && x.TokenHash == hash && x.DeliveredAt != null &&
                 x.ConsumedAt == null && x.SupersededAt == null && x.ExpiresAt > now,
            cancellationToken);
        if (challenge is null) return false;
        challenge.ConsumedAt = now;
        account.EmailConfirmed = true;
        await database.EmailChallenges.Where(x => x.AccountId == account.Id && x.Id != challenge.Id &&
                x.SupersededAt == null && x.ConsumedAt == null)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.SupersededAt, now)
                .SetProperty(x => x.ProtectedDeliveryPayload, (byte[]?)null)
                .SetProperty(x => x.NextDeliveryAt, (DateTimeOffset?)null), cancellationToken);
        await database.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        return true;
    }
}
