using AutoCompass;
using AutoCompass.Identity;
using AutoCompass.Identity.Mail;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using Testcontainers.PostgreSql;
using Xunit;

[Trait("Category", "Integration")]
public sealed class AccessTests
{
    [Fact]
    public async Task ProductionRequiresActiveOwnerAndRejectsRevokedAccess()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24))).Build();
        await database.StartAsync();
        using var cert = Certificate();
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = "Production" });
        builder.Logging.ClearProviders();
        builder.Configuration["ConnectionStrings:App"] = database.GetConnectionString();
        builder.Configuration["Tokens:Issuer"] = "test";
        builder.Configuration["Tokens:Audience"] = "mobile";
        builder.Configuration["Tokens:SigningKey"] = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        builder.WebHost.ConfigureKestrel(options => options.Listen(IPAddress.Loopback, 0, x => x.UseHttps(cert)));
        builder.AddAccountServices();
        var mailbox = new Mailbox();
        builder.Services.AddSingleton<IVerificationSender>(mailbox);
        await using var app = builder.Build();
        await using var scope = app.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<IdentityDbContext>();
        await db.Database.MigrateAsync();
        app.MapReadiness();
        app.UseAccounts();
        app.MapGet("/api/v1/accounts/test-failure", (Func<string>)(() =>
            throw new InvalidOperationException("private-marker"))).AllowAnonymous();
        await app.StartAsync();
        using var client = new HttpClient(new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, presented, _, _) => cert.Equals(presented)
        }) { BaseAddress = new Uri(app.Urls.Single() + "/api/v1/accounts/") };
        static async Task Problem(HttpResponseMessage response, int status, string code)
        {
            using (response)
            {
                Assert.Equal(status, (int)response.StatusCode);
                Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
                var body = await response.Content.ReadAsStringAsync();
                Assert.DoesNotContain("private-marker", body);
                Assert.DoesNotContain("InvalidOperationException", body);
                Assert.DoesNotContain("stackTrace", body);
                using var json = System.Text.Json.JsonDocument.Parse(body);
                Assert.Equal(status, json.RootElement.GetProperty("status").GetInt32());
                Assert.Equal(code, json.RootElement.GetProperty("code").GetString());
                Assert.False(string.IsNullOrWhiteSpace(json.RootElement.GetProperty("title").GetString()));
            }
        }
        await Problem(await client.GetAsync("test-failure"), 500, "server_error");
        await Problem(await client.GetAsync("me"), 401, "session_invalid");
        await Problem(await client.PostAsync("login",
            new StringContent("{private-marker", System.Text.Encoding.UTF8, "application/json")), 400, "invalid_request");
        await Problem(await client.PostAsync("login", new StringContent("private-marker")), 415, "unsupported_media_type");
        Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync(Readiness.Path)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("me")).StatusCode);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "invalid");
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("me")).StatusCode);
        client.DefaultRequestHeaders.Authorization = null;
        var login = new { email = "owner@example.com", password = "long test phrase" };
        var oversized = new string('a', 2049);
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("resend-confirmation",
            new { email = oversized + "@example.com" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("confirm-email",
            new { login.email, token = oversized })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("login",
            new { login.email, password = oversized })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("refresh",
            new { refreshToken = oversized })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("logout",
            new { revocationToken = oversized })).StatusCode);
        var registrations = await Task.WhenAll(client.PostAsJsonAsync("register", login),
            client.PostAsJsonAsync("register", new { email = login.email.ToUpperInvariant(), login.password }));
        Assert.All(registrations, r => Assert.Equal(HttpStatusCode.Accepted, r.StatusCode));
        Assert.Equal(1, await db.Users.CountAsync());
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("login", login)).StatusCode);
        await scope.ServiceProvider.GetRequiredService<RegistrationService>().DispatchPendingAsync(default);
        var confirm = new { login.email, token = mailbox.Token };
        var confirmations = await Task.WhenAll(client.PostAsJsonAsync("confirm-email", confirm),
            client.PostAsJsonAsync("confirm-email", confirm));
        Assert.Single(confirmations, r => r.StatusCode == HttpStatusCode.NoContent);
        Assert.Single(confirmations, r => r.StatusCode == HttpStatusCode.BadRequest);
        using var response = await client.PostAsJsonAsync("login", login);
        response.EnsureSuccessStatusCode();
        var tokens = await response.Content.ReadFromJsonAsync<SessionTokens>();
        Assert.NotNull(tokens);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", tokens.AccessToken);
        var me = await client.GetFromJsonAsync<Dictionary<string, Guid>>("me");
        Assert.Equal(tokens.AccountId, me!["accountId"]);
        await Problem(await client.GetAsync("me?accountId=private-marker"), 403, "forbidden");
        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync("me?accountId=" + Guid.NewGuid())).StatusCode);
        client.DefaultRequestHeaders.Authorization = null;
        var second = new { email = "second@example.com", password = "another test phrase" };
        Assert.Equal(HttpStatusCode.Accepted, (await client.PostAsJsonAsync("register", second)).StatusCode);
        await scope.ServiceProvider.GetRequiredService<RegistrationService>().DispatchPendingAsync(default);
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync("confirm-email",
            new { second.email, token = mailbox.Token })).StatusCode);
        using var otherResponse = await client.PostAsJsonAsync("login", second);
        otherResponse.EnsureSuccessStatusCode();
        var other = await otherResponse.Content.ReadFromJsonAsync<SessionTokens>();
        Assert.NotNull(other);
        Assert.NotEqual(tokens.AccountId, other.AccountId);
        foreach (var (current, foreign) in new[] { (other, tokens), (tokens, other) })
        {
            client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", current.AccessToken);
            var account = await client.GetFromJsonAsync<Dictionary<string, Guid>>("me");
            Assert.Equal(current.AccountId, account!["accountId"]);
            using var denied = await client.GetAsync("me?accountId=" + foreign.AccountId);
            Assert.Equal(HttpStatusCode.Forbidden, denied.StatusCode);
            Assert.DoesNotContain(foreign.AccountId.ToString(), await denied.Content.ReadAsStringAsync());
        }
        ActivityReceipt? last = null;
        for (var i = 0; i < 40; i++)
        {
            using var recorded = await client.PostAsJsonAsync("activity", new { });
            recorded.EnsureSuccessStatusCode();
            last = await recorded.Content.ReadFromJsonAsync<ActivityReceipt>();
            Assert.NotNull(last);
            Assert.Equal(TimeSpan.FromDays(30), last.InactiveAt - last.RecordedAt);
        }
        Assert.True(last!.InactiveAt > tokens.InactiveAt);
        await Problem(await client.PostAsJsonAsync("activity", new { }), 429, "rate_limit");
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync("logout", new { tokens.RevocationToken })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("me")).StatusCode);
        for (var attempt = 0; attempt <= 40; attempt++)
        {
            using var responseLimit = await client.GetAsync("me");
            if ((int)responseLimit.StatusCode != 429) continue;
            await Problem(responseLimit, 429, "rate_limit");
            return;
        }
        Assert.Fail("Expected rate limit response");
    }

    internal sealed class Mailbox : IVerificationSender
    {
        public string? Token { get; private set; }
        public Task SendAsync(string email, string token, CancellationToken cancellationToken)
        {
            Token = token;
            return Task.CompletedTask;
        }
    }

    internal static X509Certificate2 Certificate()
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
