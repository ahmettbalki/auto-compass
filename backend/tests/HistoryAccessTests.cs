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
public sealed class HistoryAccessTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task HistoryAcrossSessions()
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
        app.UseTransactions(); AutoCompass.Reports.ReportsModule.MapHistory(app);
        app.UseAccounts();
        await app.StartAsync();
        using var client = new HttpClient(new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, presented, _, _) => cert.Equals(presented)
        }) { BaseAddress = new Uri(app.Urls.Single() + "/api/v1/") };
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("garage/vehicles")).StatusCode);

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


        var email = $"fuel-{Guid.NewGuid():N}@example.com";
        var owner = await SignIn(email);
        var clio = await fixture.Vehicle(owner.AccountId);
        var egea = await fixture.Vehicle(owner.AccountId);
        var path = $"transactions/vehicles/{clio}/expenses";
        var other = $"transactions/vehicles/{egea}/expenses";
        var input = new ExpenseInput(Guid.CreateVersion7(), new(2026, 12, 10), "maintenance", 240000, "Örnek Servis", 48500, "Yağ değişimi");
        var history = $"transactions/vehicles/{clio}/history";
        using var anonymous = await client.GetAsync(history);
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);
        Assert.True(anonymous.Headers.CacheControl?.NoStore);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner.AccessToken);
        using var login = await client.PostAsJsonAsync("accounts/login", new { email, password = "long test phrase" });
        var second = (await login.Content.ReadFromJsonAsync<SessionTokens>())!;
        using var tablet = new HttpClient(new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, presented, _, _) => cert.Equals(presented)
        }) { BaseAddress = client.BaseAddress };
        tablet.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", second.AccessToken);
        async Task<JsonElement> Read(string query = "")
        {
            using var response = await tablet.GetAsync(history + query);
            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
            Assert.True(response.Headers.CacheControl?.NoStore);
            return await response.Content.ReadFromJsonAsync<JsonElement>();
        }
        Assert.False((await Read()).GetProperty("hasPayments").GetBoolean());
        Assert.Equal(HttpStatusCode.BadRequest, (await tablet.GetAsync(history + "?period=range")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await tablet.GetAsync(history + "?category=unknown")).StatusCode);
        Assert.Equal(HttpStatusCode.Created, (await client.PostAsJsonAsync(path, new ExpenseConfirmation(input))).StatusCode);
        var first = await Read();
        Assert.Equal("240000", first.GetProperty("runningCents").GetString());
        Assert.False(first.TryGetProperty("purchaseCents", out _));
        var id = first.GetProperty("items")[0].GetProperty("id").GetGuid();
        Assert.Equal(input, (await tablet.GetFromJsonAsync<ExpenseView>($"{path}/{id}"))!.Input);
        Assert.Equal(HttpStatusCode.NotFound, (await tablet.GetAsync($"{other}/{id}")).StatusCode);
        var parking = input with { DraftId = Guid.NewGuid(), Category = "parking", AmountCents = 7500 };
        Assert.Equal(HttpStatusCode.Created, (await client.PostAsJsonAsync(path, new ExpenseConfirmation(parking))).StatusCode);
        var updated = await Read();
        Assert.Equal("247500", updated.GetProperty("runningCents").GetString());
        Assert.Equal(2, updated.GetProperty("items").GetArrayLength());
        var fills = $"transactions/vehicles/{clio}/refuelings";
        var fuel = new RefuelingInput(Guid.NewGuid(), new(2026, 12, 16), "Benzin", 25000, 125050);
        Assert.Equal(HttpStatusCode.Created, (await client.PostAsJsonAsync(fills, new RefuelingConfirmation(fuel))).StatusCode);
        var combined = await Read("?period=lifetime");
        Assert.Equal("85372600", combined.GetProperty("totalCents").GetString());
        var fuelId = combined.GetProperty("items")[0].GetProperty("id").GetGuid();
        Assert.Equal(25000, (await tablet.GetFromJsonAsync<RefuelingView>($"{fills}/{fuelId}"))!.Input.Milliliters);
        var foreign = await SignIn($"foreign-{Guid.NewGuid():N}@example.com");
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", foreign.AccessToken);
        foreach (var url in new[] { history + "?period=lifetime", $"{fills}/{fuelId}", $"{path}/{id}" })
        {
            using var denied = await client.GetAsync(url);
            Assert.Equal(HttpStatusCode.NotFound, denied.StatusCode);
            Assert.DoesNotContain("runningCents", await denied.Content.ReadAsStringAsync());
        }
    }
}
