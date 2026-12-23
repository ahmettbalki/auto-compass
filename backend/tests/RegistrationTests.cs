using AutoCompass.Identity;
using AutoCompass.Identity.Mail;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using System.Net;
using System.Net.Http.Json;
using System.Net.Security;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using AutoCompass;
using Testcontainers.PostgreSql;
using Xunit;

[Trait("Category", "Integration")]
public sealed class RegistrationTests
{
    [Fact]
    public async Task HttpsEndpointsKeepRegistrationGenericAndConfirmOnlyDeliveredChallenge()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24)))
            .Build();
        await database.StartAsync();
        using var certificate = CreateCertificate();
        var sender = new CapturingSender();
        var builder = WebApplication.CreateBuilder();
        builder.Services.AddDbContext<IdentityDbContext>(options => options.UseNpgsql(database.GetConnectionString()));
        builder.Services.AddDataProtection();
        builder.Services.AddIdentityCore<Account>(options =>
        {
            options.User.AllowedUserNameCharacters = "";
            options.User.RequireUniqueEmail = true;
            options.Password.RequiredLength = 15;
            options.Password.RequireDigit = false;
            options.Password.RequireLowercase = false;
            options.Password.RequireUppercase = false;
            options.Password.RequireNonAlphanumeric = false;
        }).AddEntityFrameworkStores<IdentityDbContext>().AddDefaultTokenProviders();
        builder.Services.Configure<AutoCompass.Identity.IdentityOptions>(_ => { });
        builder.Services.AddSingleton<IVerificationSender>(sender);
        builder.Services.AddSingleton(TimeProvider.System);
        builder.Services.AddScoped<RegistrationService>();
        builder.Services.AddScoped<LoginService>();
        builder.Services.AddScoped<SessionService>();
        builder.Services.AddSingleton<TokenService>();
        builder.Services.Configure<AutoCompass.Identity.TokenOptions>(options =>
        {
            options.Issuer = "registration-tests";
            options.Audience = "registration-tests";
            options.SigningKey = "registration-tests-signing-key-long-enough";
        });
        builder.WebHost.ConfigureKestrel(options => options.Listen(IPAddress.Loopback, 0, listen => listen.UseHttps(certificate)));
        await using var app = builder.Build();
        await using (var migrationScope = app.Services.CreateAsyncScope())
            await migrationScope.ServiceProvider.GetRequiredService<IdentityDbContext>().Database.MigrateAsync();
        app.MapAccountEndpoints();
        await app.StartAsync();
        using var handler = new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, presented, _, _) => certificate.Equals(presented)
        };
        using var client = new HttpClient(handler) { BaseAddress = new Uri(app.Urls.Single()) };
        async Task<HttpResponseMessage> Accepted(string path, object body)
        {
            var elapsed = System.Diagnostics.Stopwatch.StartNew();
            var response = await client.PostAsJsonAsync(path, body);
            Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
            Assert.Empty(await response.Content.ReadAsByteArrayAsync());
            Assert.True(elapsed.ElapsedMilliseconds >= 1450, $"Early response after {elapsed.ElapsedMilliseconds} ms");
            return response;
        }
        var domain = new string('d', 63) + "." + new string('b', 63) + "." + new string('c', 61);
        foreach (var email in new[]
        {
            new string('a', 65) + "@example.com",
            new string('ü', 32) + "a@example.com",
            new string('a', 64) + "@" + domain + "a",
            new string('ü', 32) + "@" + domain + "a",
            "owner@example.com/path",
            "owner@exam/ple.com",
            "owner@example,com.test",
            "owner@-example.com",
            "owner@example-.com",
            "owner..test@example.com",
            ".owner@example.com",
            "owner.@example.com",
            "owner@exam_ple.com",
            "owner@example..com",
            "owner@.example.com",
            "owner@example.com.",
            "owner@exam ple.com",
            "a@b@example.com",
            "owner@example.com:443",
            "owner@aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.com",
        })
        {
            using var invalid = await client.PostAsJsonAsync("/api/v1/accounts/register",
                new { email, password = "a-long-passphrase-value" });
            Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        }
        Assert.Empty(sender.Delivered);
        await using (var scope = app.Services.CreateAsyncScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IdentityDbContext>();
            Assert.False(await db.Users.AnyAsync());
            Assert.False(await db.EmailChallenges.AnyAsync());
        }
        using var first = await Accepted("/api/v1/accounts/register",
            new { email = "http@example.com", password = "a-long-passphrase-value" });
        using var repeated = await Accepted("/api/v1/accounts/register",
            new { email = "http@example.com", password = "a-long-passphrase-value" });
        Assert.Equal(HttpStatusCode.Accepted, first.StatusCode);
        Assert.Equal(first.StatusCode, repeated.StatusCode);
        Assert.Single(sender.Delivered);
        const string resend = "/api/v1/accounts/resend-confirmation";
        using var unknown = await Accepted(resend, new { email = "unknown@example.com" });
        using var another = await Accepted("/api/v1/accounts/register",
            new { email = "pending@example.com", password = "a-long-passphrase-value" });
        using var pending = await Accepted(resend, new { email = "pending@example.com" });
        using var confirmed = await client.PostAsJsonAsync("/api/v1/accounts/confirm-email",
            new { email = sender.Delivered[0].Email, token = sender.Delivered[0].Token });
        Assert.Equal(HttpStatusCode.NoContent, confirmed.StatusCode);
        using var verified = await Accepted(resend, new { email = "http@example.com" });
        await using var worker = app.Services.CreateAsyncScope();
        var service = worker.ServiceProvider.GetRequiredService<RegistrationService>();
        sender.Block = new(TaskCreationOptions.RunContinuationsAsynchronously);
        var dispatch = service.DispatchPendingAsync(default);
        try
        {
            await sender.Started.Task.WaitAsync(TimeSpan.FromSeconds(15));
            var responses = await Task.WhenAll(new[] { "unknown", "http", "pending" }
                .Select(name => Accepted(resend, new { email = name + "@example.com" })))
                .WaitAsync(TimeSpan.FromSeconds(12));
            foreach (var response in responses) response.Dispose();
            Assert.False(dispatch.IsCompleted);
        }
        finally
        {
            sender.Block.SetResult();
            await dispatch;
        }
        Assert.Equal(3, sender.Delivered.Count);
        Assert.Equal("pending@example.com", sender.Delivered.Last().Email);
        await service.DispatchPendingAsync(default);
        Assert.Equal(4, sender.Delivered.Count);
        Assert.Equal("pending@example.com", sender.Delivered.Last().Email);
        foreach (var local in new[] { new string('a', 64), new string('ü', 32) })
        {
            var email = $"{local}@{domain}";
            using var boundary = await Accepted("/api/v1/accounts/register",
                new { email, password = "a-long-passphrase-value" });
            Assert.Equal(email, sender.Delivered.Last().Email);
        }

        var legacyEmail = new string('a', 65) + "@example.com";
        const string legacyPassword = "a-long-passphrase-value";
        var users = worker.ServiceProvider.GetRequiredService<UserManager<Account>>();
        var legacy = new Account
        {
            Id = Guid.CreateVersion7(), Email = legacyEmail, UserName = legacyEmail,
            EmailConfirmed = true, CreatedAt = DateTimeOffset.UtcNow
        };
        Assert.True((await users.CreateAsync(legacy, legacyPassword)).Succeeded);
        using var login = await client.PostAsJsonAsync("/api/v1/accounts/login",
            new { email = legacyEmail, password = legacyPassword });
        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
    }

    [Fact]
    public async Task FailedDeliveryRemainsEncryptedAndIsRetried()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(24)))
            .Build();
        await database.StartAsync();
        var messages = new CapturingSender { FailNext = true };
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
        services.AddSingleton<IVerificationSender>(messages);
        services.AddSingleton(TimeProvider.System);
        services.AddScoped<RegistrationService>();
        await using var provider = services.BuildServiceProvider();
        await using var scope = provider.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<IdentityDbContext>();
        await context.Database.MigrateAsync();
        var registration = scope.ServiceProvider.GetRequiredService<RegistrationService>();
        await registration.RegisterAsync("retry@example.com", "a-long-passphrase-value", default);
        var challenge = await context.EmailChallenges.SingleAsync();
        Assert.Null(challenge.DeliveredAt);
        Assert.NotNull(challenge.ProtectedDeliveryPayload);
        Assert.DoesNotContain(messages.Delivered.Single().Token,
            System.Text.Encoding.UTF8.GetString(challenge.ProtectedDeliveryPayload!));
        challenge.NextDeliveryAt = DateTimeOffset.UtcNow.AddSeconds(-1);
        await context.SaveChangesAsync();
        await registration.DispatchPendingAsync(default);
        Assert.NotNull((await context.EmailChallenges.SingleAsync()).DeliveredAt);
        Assert.Equal(2, messages.Delivered.Count);

        // İkinci istek eski hesap durumunu bellekte tutarken doğrulama tamamlanır.
        await using var other = provider.CreateAsyncScope();
        var queued = ActivatorUtilities.CreateInstance<RegistrationService>(other.ServiceProvider, true);
        await queued.ResendAsync("retry@example.com", default);
        Assert.Equal(2, await context.EmailChallenges.CountAsync());
        Assert.True(await registration.ConfirmAsync("retry@example.com", messages.Delivered.Last().Token, default));
        await queued.ResendAsync("retry@example.com", default);
        await queued.DispatchPendingAsync(default);
        Assert.Equal(2, messages.Delivered.Count);
        Assert.Equal(2, await context.EmailChallenges.CountAsync());
        Assert.False(await context.EmailChallenges.AnyAsync(x => x.ProtectedDeliveryPayload != null));
    }

    [Fact]
    public async Task ConfirmationIsSingleUseAndResendInvalidatesPreviousToken()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(24)))
            .Build();
        await database.StartAsync();

        var messages = new CapturingSender();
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
        services.AddSingleton<IVerificationSender>(messages);
        var clock = new IdentityTestClock();
        services.AddSingleton<TimeProvider>(clock);
        services.AddScoped<RegistrationService>();
        await using var provider = services.BuildServiceProvider();
        await using (var scope = provider.CreateAsyncScope())
        {
            var context = scope.ServiceProvider.GetRequiredService<IdentityDbContext>();
            await context.Database.MigrateAsync();
            var registration = scope.ServiceProvider.GetRequiredService<RegistrationService>();
            await registration.RegisterAsync("Owner@example.com", "a-long-passphrase-value", default);
            Assert.Single(messages.Delivered);
            Assert.False((await scope.ServiceProvider.GetRequiredService<UserManager<Account>>()
                .FindByEmailAsync("owner@example.com"))!.EmailConfirmed);
        }

        await using (var scope = provider.CreateAsyncScope())
        {
            var registration = scope.ServiceProvider.GetRequiredService<RegistrationService>();
            clock.Now = clock.Now.AddMinutes(1);
            await registration.ResendAsync("OWNER@example.com", default);
            Assert.Equal(2, messages.Delivered.Count);
            Assert.False(await registration.ConfirmAsync("owner@example.com", messages.Delivered[0].Token, default));
            clock.Now = clock.Now.AddHours(24).AddMilliseconds(-1);
            Assert.True(await registration.ConfirmAsync("owner@example.com", messages.Delivered[1].Token, default));
            Assert.False(await registration.ConfirmAsync("owner@example.com", messages.Delivered[1].Token, default));
            await registration.RegisterAsync("boundary@example.com", "a-long-passphrase-value", default);
            Assert.Equal(3, messages.Delivered.Count);
            clock.Now = clock.Now.AddHours(24);
            Assert.False(await registration.ConfirmAsync("boundary@example.com", messages.Delivered[2].Token, default));
            clock.Now = clock.Now.AddSeconds(1);
            Assert.False(await registration.ConfirmAsync("boundary@example.com", messages.Delivered[2].Token, default));
        }
    }

    private sealed class CapturingSender : IVerificationSender
    {
        public List<(string Email, string Token)> Delivered { get; } = [];
        public TaskCompletionSource? Block { get; set; }
        public TaskCompletionSource Started { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public bool FailNext { get; set; }
        public Task SendAsync(string email, string token, CancellationToken cancellationToken)
        {
            Delivered.Add((email, token));
            if (FailNext)
            {
                FailNext = false;
                throw new HttpRequestException("mail unavailable");
            }
            if (Block == null) return Task.CompletedTask;
            Started.TrySetResult();
            return Block.Task;
        }
    }

    private static X509Certificate2 CreateCertificate()
    {
        using var key = RSA.Create(2048);
        var request = new CertificateRequest("CN=localhost", key, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        var names = new SubjectAlternativeNameBuilder();
        names.AddIpAddress(IPAddress.Loopback);
        names.AddDnsName("localhost");
        request.CertificateExtensions.Add(names.Build());
        using var issued = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddMinutes(-1), DateTimeOffset.UtcNow.AddHours(1));
        return X509CertificateLoader.LoadPkcs12(issued.Export(X509ContentType.Pkcs12), (string?)null,
            OperatingSystem.IsWindows() ? X509KeyStorageFlags.DefaultKeySet : X509KeyStorageFlags.EphemeralKeySet);
    }
}
