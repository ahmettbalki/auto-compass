using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace AutoCompass.Identity;

public sealed class LoginService(
    UserManager<Account> users,
    IdentityDbContext database,
    SessionService sessions,
    IOptions<AutoCompass.Identity.IdentityOptions> settings,
    TimeProvider clock)
{
    public async Task<LoginResult> LoginAsync(string? email, string? password, CancellationToken cancellationToken)
    {
        if (!AccountErrors.ValidEmail(email) || !AccountErrors.ValidPassword(password))
            return LoginResult.Invalid;
        var account = await users.FindByEmailAsync(email.Trim());
        if (account is null || !account.EmailConfirmed)
        {
            _ = users.PasswordHasher.HashPassword(new Account(), password);
            return LoginResult.Invalid;
        }
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        await database.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT 1 FROM \"Accounts\" WHERE \"Id\" = {account.Id} FOR UPDATE", cancellationToken);
        await database.Entry(account).ReloadAsync(cancellationToken);
        var now = clock.GetUtcNow();
        if (account.LoginBlockedUntil > now)
        {
            _ = users.PasswordHasher.HashPassword(account, password);
            return LoginResult.Invalid;
        }
        if (!await users.CheckPasswordAsync(account, password))
        {
            var threshold = settings.Value.FailedLoginLimit;
            var until = now.Add(settings.Value.LoginBlockDuration);
            await database.Users.Where(x => x.Id == account.Id).ExecuteUpdateAsync(update => update
                .SetProperty(x => x.LoginBlockedUntil,
                    x => x.FailedLoginCount + 1 >= threshold ? until : x.LoginBlockedUntil)
                .SetProperty(x => x.FailedLoginCount,
                    x => x.FailedLoginCount + 1 >= threshold ? 0 : x.FailedLoginCount + 1),
                cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return LoginResult.Invalid;
        }

        if (account.LoginBlockedUntil is { } activeBlock && activeBlock > now)
            return LoginResult.Invalid;
        account.FailedLoginCount = 0;
        account.LoginBlockedUntil = null;
        account.LastActivityAt = now;
        await database.SaveChangesAsync(cancellationToken);
        var tokens = await sessions.CreateAsync(account.Id, cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        return LoginResult.Success(account.Id, now, tokens);
    }
}

public sealed record LoginResult(bool Succeeded, Guid? AccountId, DateTimeOffset? AuthenticatedAt, SessionTokens? Tokens)
{
    public static LoginResult Invalid { get; } = new(false, null, null, null);
    public static LoginResult Success(Guid id, DateTimeOffset at, SessionTokens tokens) => new(true, id, at, tokens);
}
