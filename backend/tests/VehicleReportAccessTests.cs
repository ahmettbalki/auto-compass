using AutoCompass.Garage;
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
using System.Text.Json;
using AutoCompass.Transactions;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class VehicleReportAccessTests(RefuelingFixture fixture)
{
    private sealed record Devices(HttpClient Phone, HttpClient Tablet, HttpClient Anonymous,
        HttpClient Foreign, Guid Vehicle, Guid Other)
    {
        public string Path => $"transactions/vehicles/{Vehicle}/report";
    }

    private async Task WithDevices(Func<Devices, Task> test)
    {
        using var cert = AccessTests.Certificate();
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = "Test" });
        builder.Logging.ClearProviders();
        await using var databaseContext = fixture.Open();
        builder.Configuration["ConnectionStrings:App"] = databaseContext.Database.GetConnectionString();
        builder.Configuration["Tokens:Issuer"] = "test";
        builder.Configuration["Tokens:Audience"] = "mobile";
        builder.Configuration["Tokens:SigningKey"] = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        builder.WebHost.ConfigureKestrel(o => o.Listen(IPAddress.Loopback, 0, x => x.UseHttps(cert)));
        builder.AddAccountServices();
        builder.AddGarageServices();
        builder.AddTransactionsServices();
        builder.Services.AddScoped<ITransactionHistoryReader>(sp => new TransactionHistoryReader(
            sp.GetRequiredService<TransactionsDbContext>(), sp.GetRequiredService<IVehiclePurchaseReader>(), new GarageClock()));
        var mailbox = new AccessTests.Mailbox();
        builder.Services.AddSingleton<IVerificationSender>(mailbox);
        await using var app = builder.Build();
        await using var scope = app.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<IdentityDbContext>().Database.MigrateAsync();
        app.UseGarage();
        app.UseTransactions();
        AutoCompass.Reports.ReportsModule.MapHistory(app);
        app.UseAccounts();
        await app.StartAsync();
        HttpClient Client(string? token = null)
        {
            var device = new HttpClient(new HttpClientHandler
            {
                ServerCertificateCustomValidationCallback = (_, presented, _, _) => cert.Equals(presented)
            }) { BaseAddress = new Uri(app.Urls.Single() + "/api/v1/") };
            if (token is not null) device.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);
            return device;
        }
        using var client = Client();
        async Task<SessionTokens> SignIn(string email)
        {
            var login = new { email, password = "long test phrase" };
            Assert.Equal(HttpStatusCode.Accepted, (await client.PostAsJsonAsync("accounts/register", login)).StatusCode);
            await scope.ServiceProvider.GetRequiredService<RegistrationService>().DispatchPendingAsync(default);
            Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync("accounts/confirm-email",
                new { email, token = mailbox.Token })).StatusCode);
            using var response = await client.PostAsJsonAsync("accounts/login", login);
            response.EnsureSuccessStatusCode();
            return (await response.Content.ReadFromJsonAsync<SessionTokens>())!;
        }

        var email = $"changes-{Guid.NewGuid():N}@example.com";
        var owner = await SignIn(email);
        var clio = await fixture.Vehicle(owner.AccountId);
        var egea = await fixture.Vehicle(owner.AccountId);
        using var loginResponse = await client.PostAsJsonAsync("accounts/login", new { email, password = "long test phrase" });
        loginResponse.EnsureSuccessStatusCode();
        var second = (await loginResponse.Content.ReadFromJsonAsync<SessionTokens>())!;
        Assert.Equal(owner.AccountId, second.AccountId);
        var stranger = await SignIn($"other-{Guid.NewGuid():N}@example.com");
        using var phone = Client(owner.AccessToken);
        using var tablet = Client(second.AccessToken);
        using var foreign = Client(stranger.AccessToken);
        await test(new(phone, tablet, client, foreign, clio, egea));
    }

    [Fact]
    public Task OwnerOnly() => WithDevices(async d =>
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await d.Anonymous.GetAsync(d.Path)).StatusCode);
        foreach (var path in new[] { d.Path, $"transactions/vehicles/{Guid.NewGuid()}/report" })
        {
            using var denied = await d.Foreign.GetAsync(path);
            Assert.Equal(HttpStatusCode.NotFound, denied.StatusCode);
            Assert.True(denied.Headers.CacheControl?.NoStore);
            var body = await denied.Content.ReadAsStringAsync();
            Assert.DoesNotContain("runningCents", body);
            Assert.DoesNotContain("consumption", body);
        }
    });

    [Fact]
    public Task DateBounds() => WithDevices(async d =>
    {
        foreach (var range in new[] { "2020-06-14&to=2026-12-23", "2026-12-22&to=2026-12-24",
            "2026-12-23&to=2026-12-22", "2026-12-23" })
            Assert.Equal(HttpStatusCode.BadRequest,
                (await d.Phone.GetAsync(d.Path + "?period=range&from=" + range)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await d.Phone.GetAsync(d.Path + "?category=fuel")).StatusCode);
        var empty = await d.Phone.GetFromJsonAsync<JsonElement>(d.Path + "?period=range&from=2020-06-15&to=2026-12-23");
        Assert.Equal("0", empty.GetProperty("runningCents").GetString());
        Assert.False(empty.TryGetProperty("purchaseCents", out _));
    });

    [Fact]
    public Task SecondDeviceRefresh() => WithDevices(async d =>
    {
        var path = $"transactions/vehicles/{d.Vehicle}";
        async Task<RefuelingView> Add(int day, long ml, long? km)
        {
            var input = new RefuelingInput(Guid.NewGuid(), new(2026, 12, day), "Benzin", ml, ml * 5,
                Odometer: km, Tank: km == null ? "partial" : "full");
            using var response = await d.Phone.PostAsJsonAsync(path + "/refuelings", new RefuelingConfirmation(input));
            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            return (await response.Content.ReadFromJsonAsync<RefuelingResult>())!.Saved!;
        }
        async Task Check(string ml, string? tenths)
        {
            using var response = await d.Tablet.GetAsync(d.Path);
            response.EnsureSuccessStatusCode();
            Assert.True(response.Headers.CacheControl?.NoStore);
            var data = await response.Content.ReadFromJsonAsync<JsonElement>();
            Assert.Equal(ml, data.GetProperty("purchasedMilliliters").GetString());
            var calculation = data.GetProperty("consumption");
            Assert.Equal(tenths, calculation.TryGetProperty("tenths", out var n) ? n.GetString() : null);
            Assert.False(data.TryGetProperty("items", out _));
        }
        await Add(2, 30000, 48000);
        var middle = await Add(8, 10000, null);
        var last = await Add(16, 25000, 48500);
        await Check("65000", "70");
        var other = await d.Tablet.GetFromJsonAsync<JsonElement>($"transactions/vehicles/{d.Other}/report");
        Assert.Equal("0", other.GetProperty("runningCents").GetString());
        var edit = new PaymentEdit(middle.Version, Refueling: middle.Input with { Milliliters = 15000 });
        using var updated = await d.Phone.PostAsJsonAsync($"{path}/payments/{middle.Id}/edit",
            new EditConfirmation(Guid.NewGuid(), edit));
        updated.EnsureSuccessStatusCode();
        await Check("70000", "80");
        using var removed = await d.Phone.PostAsJsonAsync($"{path}/payments/{last.Id}/delete",
            new DeleteConfirmation(Guid.NewGuid(), last.Version, true));
        removed.EnsureSuccessStatusCode();
        await Check("45000", null);
    });
}
