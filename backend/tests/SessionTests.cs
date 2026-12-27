using AutoCompass.Identity;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using System.Security.Cryptography;
using Testcontainers.PostgreSql;
using Xunit;

[Trait("Category", "Integration")]
public sealed class SessionTests
{
    private sealed class Clock : TimeProvider
    {
        public DateTimeOffset Now = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);
        public override DateTimeOffset GetUtcNow() => Now;
    }

    [Fact]
    public async Task OnlyOwnerActivityExtendsSessionAndReplayRevokesOnlyItsFamily()
    {
        await using var postgres = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24))).Build();
        await postgres.StartAsync();
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseNpgsql(postgres.GetConnectionString()).Options;
        await using var db = new IdentityDbContext(options);
        await db.Database.MigrateAsync();
        await db.Database.MigrateAsync();
        Assert.Empty(await db.Database.GetPendingMigrationsAsync());
        var owner = Guid.CreateVersion7();
        db.Users.Add(new Account { Id = owner, EmailConfirmed = true });
        await db.SaveChangesAsync();
        var clock = new Clock();
        var tokens = new TokenService(Options.Create(new TokenOptions
        {
            Issuer = "test", Audience = "device", SigningKey = Convert.ToHexString(RandomNumberGenerator.GetBytes(32))
        }), clock);
        var sessions = new SessionService(db, tokens, Options.Create(new IdentityOptions()), clock,
            new EphemeralDataProtectionProvider());
        var phone = await sessions.CreateAsync(owner, default);
        var id = (await db.DeviceSessions.SingleAsync()).Id;
        var tablet = await sessions.CreateAsync(owner, default);
        var other = await sessions.CreateAsync(owner, default);
        Assert.Null(await sessions.RotateAsync(phone.RevocationToken, default));
        var rotated = await sessions.RotateAsync(other.RefreshToken, default);
        Assert.NotNull(rotated);
        Assert.Null(await sessions.RotateAsync(other.RefreshToken, default));
        Assert.Null(await sessions.RotateAsync(rotated.RefreshToken, default));
        clock.Now = phone.InactiveAt.AddSeconds(-1);
        Assert.False(await sessions.RecordActivityAsync(id, Guid.NewGuid(), default));
        Assert.True(await sessions.IsActiveAsync(id, owner, default));
        var passive = await sessions.RotateAsync(tablet.RefreshToken, default);
        Assert.NotNull(passive);
        Assert.Equal(tablet.InactiveAt, passive.InactiveAt);
        Assert.True(await sessions.RecordActivityAsync(id, owner, default));
        clock.Now = phone.InactiveAt;
        var expired = await sessions.RotateWithReasonAsync(passive.RefreshToken, default);
        Assert.Null(expired.Tokens);
        Assert.True(expired.Inactive);
        Assert.Null(await sessions.RotateAsync(passive.RefreshToken, default));
        Assert.False((await sessions.RotateWithReasonAsync(passive.RefreshToken, default)).Inactive);
        Assert.NotNull(await sessions.RotateAsync(phone.RefreshToken, default));
        await sessions.RevokeAsync(phone.RevocationToken, default);
        await sessions.RevokeAsync(phone.RevocationToken, default);
        Assert.False(await sessions.IsActiveAsync(id, owner, default));
    }
}
