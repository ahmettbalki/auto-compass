using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.Security.Cryptography;

namespace AutoCompass.Identity;

public sealed class SessionService(
    IdentityDbContext database, TokenService tokens, IOptions<IdentityOptions> settings,
    TimeProvider clock, IDataProtectionProvider protection)
{
    private readonly IDataProtector refresh = protection.CreateProtector("Identity.Refresh.v1");
    private readonly IDataProtector revoke = protection.CreateProtector("Identity.Revoke.v1");

    private static Guid? Read(IDataProtector protector, string value)
    {
        if (!AccountErrors.ValidSessionToken(value)) return null;
        try { return Guid.TryParse(protector.Unprotect(value), out var id) ? id : null; }
        catch (CryptographicException) { return null; }
    }

    private SessionTokens Issue(DeviceSession session)
    {
        var access = tokens.CreateAccessToken(session.AccountId, session.Id);
        var value = refresh.Protect(session.Id.ToString());
        session.RefreshTokenHash = TokenService.CreateRefreshTokenHash(value);
        return new(session.AccountId, access.AccessToken, value, revoke.Protect(session.Id.ToString()),
            access.ExpiresAt, session.AbsoluteExpiresAt);
    }

    public async Task<SessionTokens> CreateAsync(Guid accountId, CancellationToken cancellationToken)
    {
        var now = clock.GetUtcNow();
        var session = new DeviceSession
        {
            Id = Guid.CreateVersion7(), AccountId = accountId,
            TokenFamilyId = Guid.CreateVersion7(), CreatedAt = now, LastActivityAt = now,
            AbsoluteExpiresAt = now.Add(settings.Value.InactivityLimit)
        };
        var result = Issue(session);
        database.DeviceSessions.Add(session);
        await database.SaveChangesAsync(cancellationToken);
        return result;
    }

    private IQueryable<DeviceSession> Active(Guid id, DateTimeOffset now) =>
        database.DeviceSessions.Where(x => x.Id == id && x.RevokedAt == null &&
            x.AbsoluteExpiresAt > now && x.Account.EmailConfirmed);

    public async Task<SessionTokens?> RotateAsync(string refreshToken, CancellationToken cancellationToken) =>
        (await RotateWithReasonAsync(refreshToken, cancellationToken)).Tokens;

    public async Task<(SessionTokens? Tokens, bool Inactive)> RotateWithReasonAsync(
        string refreshToken, CancellationToken cancellationToken)
    {
        if (Read(refresh, refreshToken) is not Guid id) return (null, false);
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        var session = await database.DeviceSessions
            .FromSqlInterpolated($"SELECT * FROM \"DeviceSessions\" WHERE \"Id\" = {id} FOR UPDATE")
            .AsNoTracking().SingleOrDefaultAsync(cancellationToken);
        if (session is null || session.RevokedAt != null) return (null, false);
        var now = clock.GetUtcNow();
        var matches = CryptographicOperations.FixedTimeEquals(session.RefreshTokenHash,
                TokenService.CreateRefreshTokenHash(refreshToken));
        if (!matches || !await Active(id, now).AnyAsync(cancellationToken))
        {
            await CloseAsync(id, cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return (null, matches && session.AbsoluteExpiresAt <= now);
        }
        var result = Issue(session);
        await database.DeviceSessions.Where(x => x.Id == id).ExecuteUpdateAsync(update => update
            .SetProperty(x => x.RefreshTokenHash, session.RefreshTokenHash)
            .SetProperty(x => x.Version, x => x.Version + 1), cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        return (result, false);
    }

    public Task<bool> IsActiveAsync(Guid id, Guid owner, CancellationToken ct) =>
        Active(id, clock.GetUtcNow()).AnyAsync(x => x.AccountId == owner, ct);

    public async Task<bool> RecordActivityAsync(Guid id, Guid owner, CancellationToken ct) =>
        await ExtendAsync(id, owner, ct) != null;

    public async Task<ActivityReceipt?> ExtendAsync(Guid id, Guid owner, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var until = now.Add(settings.Value.InactivityLimit);
        return await Active(id, now).Where(x => x.AccountId == owner && x.LastActivityAt <= now)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.LastActivityAt, now)
                .SetProperty(x => x.AbsoluteExpiresAt, until), ct) == 1
            ? new ActivityReceipt(now, until) : null;
    }

    private Task CloseAsync(Guid id, CancellationToken ct) =>
        database.DeviceSessions.Where(x => x.Id == id && x.RevokedAt == null)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.RevokedAt, clock.GetUtcNow()), ct);

    public Task RevokeAsync(string value, CancellationToken ct) =>
        (Read(revoke, value) ?? Read(refresh, value)) is Guid id ? CloseAsync(id, ct) : Task.CompletedTask;
}

public sealed record ActivityReceipt(DateTimeOffset RecordedAt, DateTimeOffset InactiveAt);

public sealed record SessionTokens(Guid AccountId, string AccessToken, string RefreshToken,
    string RevocationToken, DateTimeOffset ExpiresAt, DateTimeOffset InactiveAt);
