using AutoCompass.Identity;
using AutoCompass.Identity.Mail;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Testcontainers.PostgreSql;
using Xunit;

[Trait("Category", "Integration")]
public sealed class LoginTests
{
    [Fact]
    public async Task FourFailuresCanBeClearedBySuccessAndFifthFailureBlocksForFifteenMinutes()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(24)))
            .Build();
        await database.StartAsync();
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddDataProtection();
        services.AddDbContext<IdentityDbContext>(options => options.UseNpgsql(database.GetConnectionString()));
        services.AddIdentityCore<Account>(options =>
        {
            options.User.RequireUniqueEmail = true;
            options.Password.RequiredLength = 15;
            options.Password.RequireDigit = false;
            options.Password.RequireLowercase = false;
            options.Password.RequireUppercase = false;
            options.Password.RequireNonAlphanumeric = false;
        }).AddEntityFrameworkStores<IdentityDbContext>().AddDefaultTokenProviders();
        services.Configure<AutoCompass.Identity.IdentityOptions>(_ => { });
        services.Configure<AutoCompass.Identity.TokenOptions>(options =>
        {
            options.Issuer = "auto-compass-tests";
            options.Audience = "auto-compass-tests";
            options.SigningKey = "test-signing-key-long-enough-for-hmac-sha256";
        });
        services.AddSingleton<IVerificationSender, NoopSender>();
        var clock = new IdentityTestClock();
        services.AddSingleton<TimeProvider>(clock);
        services.AddSingleton<TokenService>();
        services.AddScoped<RegistrationService>();
        services.AddScoped<SessionService>();
        services.AddScoped<LoginService>();
        await using var provider = services.BuildServiceProvider();
        await using var scope = provider.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<IdentityDbContext>();
        await context.Database.MigrateAsync();
        var registration = scope.ServiceProvider.GetRequiredService<RegistrationService>();
        await registration.RegisterAsync("login@example.com", "a-long-passphrase-value", default);
        var sender = (NoopSender)scope.ServiceProvider.GetRequiredService<IVerificationSender>();
        Assert.True(await registration.ConfirmAsync("login@example.com", sender.Token!, default));
        var challenge = await context.EmailChallenges.SingleAsync();
        var user = await scope.ServiceProvider.GetRequiredService<UserManager<Account>>()
            .FindByEmailAsync("login@example.com");
        Assert.NotNull(user);
        Assert.NotNull(challenge.DeliveredAt);

        var login = scope.ServiceProvider.GetRequiredService<LoginService>();
        for (var i = 0; i < 4; i++)
            Assert.False((await login.LoginAsync("missing@example.com", "wrong-password", default)).Succeeded);
        for (var i = 0; i < 4; i++)
            Assert.False((await login.LoginAsync("login@example.com", "wrong-password", default)).Succeeded);
        var successful = await login.LoginAsync("login@example.com", "a-long-passphrase-value", default);
        Assert.True(successful.Succeeded);
        Assert.Equal(0, (await context.Users.AsNoTracking().SingleAsync()).FailedLoginCount);
        var sessions = scope.ServiceProvider.GetRequiredService<SessionService>();
        var originalRefresh = successful.Tokens!.RefreshToken;
        var rotated = await sessions.RotateAsync(originalRefresh, default);
        Assert.NotNull(rotated);
        Assert.Null(await sessions.RotateAsync(originalRefresh, default));
        await sessions.RevokeAsync(rotated!.RefreshToken, default);
        Assert.Null(await sessions.RotateAsync(rotated.RefreshToken, default));
        for (var i = 0; i < 5; i++)
            Assert.False((await login.LoginAsync("login@example.com", "wrong-password", default)).Succeeded);
        context.ChangeTracker.Clear();
        user = await scope.ServiceProvider.GetRequiredService<UserManager<Account>>().FindByEmailAsync("login@example.com");
        Assert.True(user?.LoginBlockedUntil > DateTimeOffset.UtcNow.AddMinutes(14),
            $"lock not persisted: {user?.LoginBlockedUntil:o}; count: {user?.FailedLoginCount}");
        Assert.False((await login.LoginAsync("login@example.com", "a-long-passphrase-value", default)).Succeeded);
        Assert.Equal(clock.Now.AddMinutes(15), user!.LoginBlockedUntil);
        clock.Now = user.LoginBlockedUntil!.Value.AddMilliseconds(-1);
        Assert.False((await login.LoginAsync("login@example.com", "a-long-passphrase-value", default)).Succeeded);
        clock.Now = clock.Now.AddMilliseconds(1);
        Assert.True((await login.LoginAsync("login@example.com", "a-long-passphrase-value", default)).Succeeded);
    }

    private sealed class NoopSender : IVerificationSender
    {
        public string? Token { get; private set; }
        public Task SendAsync(string email, string token, CancellationToken cancellationToken)
        {
            Token = token;
            return Task.CompletedTask;
        }
    }
}
