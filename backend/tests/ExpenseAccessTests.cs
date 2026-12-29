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
public sealed class ExpenseAccessTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task OwnerDevicesShareOnlyTheirVehiclesOverHttps()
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
        var mailbox = new AccessTests.Mailbox();
        builder.Services.AddSingleton<IVerificationSender>(mailbox);
        await using var app = builder.Build();
        await using var scope = app.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<IdentityDbContext>().Database.MigrateAsync();
        app.UseGarage();
        app.UseTransactions();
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
        async Task Denied(HttpStatusCode status, Guid id)
        {
            using var list = await client.GetAsync(path);
            using var detail = await client.GetAsync($"{path}/{id}");
            using var preview = await client.PostAsJsonAsync($"{path}/preview", input);
            using var save = await client.PostAsJsonAsync(path, new ExpenseConfirmation(input));
            foreach (var response in new[] { list, detail, preview, save })
            {
                Assert.Equal(status, response.StatusCode);
                Assert.True(response.Headers.CacheControl?.NoStore);
                var body = await response.Content.ReadFromJsonAsync<JsonElement>();
                Assert.Equal(status == HttpStatusCode.Unauthorized ? "session_invalid" : "not_found",
                    body.GetProperty("code").GetString());
                Assert.DoesNotContain("business", body.GetRawText());
                Assert.DoesNotContain("description", body.GetRawText());
                Assert.DoesNotContain("previous", body.GetRawText());
            }
        }
        await Denied(HttpStatusCode.Unauthorized, Guid.NewGuid());
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner.AccessToken);
        using var login = await client.PostAsJsonAsync("accounts/login", new { email, password = "long test phrase" });
        var second = (await login.Content.ReadFromJsonAsync<SessionTokens>())!;
        using var tablet = new HttpClient(new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, presented, _, _) => cert.Equals(presented)
        }) { BaseAddress = client.BaseAddress };
        tablet.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", second.AccessToken);
        using var check = await client.PostAsJsonAsync($"{path}/preview", input);
        Assert.Equal(HttpStatusCode.OK, check.StatusCode);
        Assert.Empty((await tablet.GetFromJsonAsync<ExpenseList>(other))!.Items);
        var parking = new ExpenseInput(Guid.CreateVersion7(), new(2026, 12, 9), "parking", 7500, "Merkez Otopark");
        using var parked = await tablet.PostAsJsonAsync(other, new ExpenseConfirmation(parking));
        Assert.Equal(HttpStatusCode.Created, parked.StatusCode);
        var egeaRow = Assert.Single((await tablet.GetFromJsonAsync<ExpenseList>(other))!.Items);
        Assert.Equal(egea, egeaRow.VehicleId);
        Assert.Equal(parking, egeaRow.Input);
        using var saved = await client.PostAsJsonAsync(path, new ExpenseConfirmation(input));
        Assert.Equal(HttpStatusCode.Created, saved.StatusCode);
        Assert.True(saved.Headers.CacheControl?.NoStore);
        var row = Assert.Single((await tablet.GetFromJsonAsync<ExpenseList>(path))!.Items);
        Assert.Equal(input, row.Input);
        Assert.Equal(row, await tablet.GetFromJsonAsync<ExpenseView>($"{path}/{row.Id}"));
        var refreshed = (await tablet.GetFromJsonAsync<ExpenseList>(other))!.Items;
        Assert.DoesNotContain(refreshed, item => item.VehicleId == clio);
        Assert.Equal(egeaRow, Assert.Single(refreshed));
        Assert.Equal(HttpStatusCode.NotFound, (await tablet.GetAsync($"{other}/{row.Id}")).StatusCode);
        var foreign = await SignIn($"foreign-{Guid.NewGuid():N}@example.com");
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", foreign.AccessToken);
        await Denied(HttpStatusCode.NotFound, row.Id);
        Assert.Single((await tablet.GetFromJsonAsync<ExpenseList>(path))!.Items);
    }
}
