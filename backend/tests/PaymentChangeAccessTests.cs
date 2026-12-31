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
public sealed class PaymentChangeAccessTests(RefuelingFixture fixture)
{
    private sealed record Devices(HttpClient Phone, HttpClient Tablet, HttpClient Anonymous,
        HttpClient Foreign, Guid Vehicle, Guid Other, ExpenseView Row)
    {
        public string Path => $"transactions/vehicles/{Vehicle}/payments/{Row.Id}";
        public string Detail => $"transactions/vehicles/{Vehicle}/expenses/{Row.Id}";
        public PaymentEdit Edit(long cents, long version = 1) =>
            new(version, Row.Input with { AmountCents = cents });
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
        var mailbox = new AccessTests.Mailbox();
        builder.Services.AddSingleton<IVerificationSender>(mailbox);
        await using var app = builder.Build();
        await using var scope = app.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<IdentityDbContext>().Database.MigrateAsync();
        app.UseGarage();
        app.UseTransactions();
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
        var input = new ExpenseInput(Guid.NewGuid(), new(2026, 12, 10), "maintenance", 240000, "Servis", 48500, "Yağ");
        using var created = await phone.PostAsJsonAsync($"transactions/vehicles/{clio}/expenses", new ExpenseConfirmation(input));
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var row = (await created.Content.ReadFromJsonAsync<ExpenseResult>())!.Saved!;
        Assert.Equal(1, row.Version);
        await test(new(phone, tablet, client, foreign, clio, egea, row));
    }

    private static async Task<JsonElement> Problem(HttpResponseMessage response, HttpStatusCode status, string code)
    {
        using (response)
        {
            Assert.Equal(status, response.StatusCode);
            Assert.True(response.Headers.CacheControl?.NoStore);
            Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
            var body = await response.Content.ReadFromJsonAsync<JsonElement>();
            Assert.Equal(code, body.GetProperty("code").GetString());
            if (code is "deleted" or "not_found" or "session_invalid")
                Assert.All(body.EnumerateObject(), property =>
                    Assert.Contains(property.Name, new[] { "type", "title", "status", "code", "traceId" }));
            return body;
        }
    }

    private static async Task<PaymentChangeResult> Success(HttpResponseMessage response)
    {
        using (response)
        {
            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
            Assert.True(response.Headers.CacheControl?.NoStore);
            return (await response.Content.ReadFromJsonAsync<PaymentChangeResult>())!;
        }
    }

    [Fact]
    public Task SecondDeviceSeesCorrection() => WithDevices(async d =>
    {
        Assert.Equal(d.Row, await d.Tablet.GetFromJsonAsync<ExpenseView>(d.Detail));
        var edit = d.Edit(210000);
        var preview = await Success(await d.Phone.PostAsJsonAsync($"{d.Path}/preview", edit));
        Assert.NotNull(preview.Preview);
        Assert.False(preview.Applied);
        Assert.Equal(d.Row, await d.Tablet.GetFromJsonAsync<ExpenseView>(d.Detail));
        var command = new EditConfirmation(Guid.NewGuid(), edit);
        Assert.True((await Success(await d.Phone.PostAsJsonAsync($"{d.Path}/edit", command))).Applied);
        Assert.True((await Success(await d.Phone.PostAsJsonAsync($"{d.Path}/edit", command))).Replayed);
        var updated = await d.Tablet.GetFromJsonAsync<ExpenseView>(d.Detail);
        Assert.Equal(d.Row with { Input = edit.Expense!, Version = 2 }, updated);
        await Problem(await d.Phone.PostAsJsonAsync($"{d.Path}/edit", command with { Edit = d.Edit(220000) }),
            HttpStatusCode.Conflict, "request_conflict");
        await Problem(await d.Phone.PostAsJsonAsync($"{d.Path}/preview", d.Edit(0, 2)),
            HttpStatusCode.BadRequest, "invalid_amount");

        var list = $"transactions/vehicles/{d.Vehicle}/refuelings";
        var fuel = new RefuelingInput(Guid.NewGuid(), d.Row.Input.Date, "Benzin", 25000, 125050, "İzmir", 48500, 500000);
        using var created = await d.Tablet.PostAsJsonAsync(list, new RefuelingConfirmation(fuel));
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var fill = (await created.Content.ReadFromJsonAsync<RefuelingResult>())!.Saved!;
        var path = $"transactions/vehicles/{d.Vehicle}/payments/{fill.Id}";
        var change = new PaymentEdit(fill.Version, Refueling: fill.Input with { Station = null });
        var review = await Success(await d.Phone.PostAsJsonAsync($"{path}/preview", change));
        Assert.Equal("125000", review.Preview!.CalculatedCents);
        var saved = await Success(await d.Phone.PostAsJsonAsync($"{path}/edit", new EditConfirmation(Guid.NewGuid(), change)));
        Assert.True(saved.Applied);
        var detail = await d.Tablet.GetFromJsonAsync<RefuelingView>($"{list}/{fill.Id}");
        Assert.Equal(fill with { Input = change.Refueling!, Version = 2 }, detail);
        var expenses = await d.Tablet.GetFromJsonAsync<ExpenseList>($"transactions/vehicles/{d.Vehicle}/expenses");
        Assert.Equal(updated, Assert.Single(expenses!.Items));
        Assert.Equal(335050, updated!.Input.AmountCents + detail!.Input.AmountCents);
    });

    [Fact]
    public Task NewDuplicateRequiresExplicitConfirmation() => WithDevices(async d =>
    {
        var edit = d.Edit(210000);
        var check = await Success(await d.Phone.PostAsJsonAsync($"{d.Path}/preview", edit));
        Assert.Null(check.Preview!.Previous);
        var list = $"transactions/vehicles/{d.Vehicle}/expenses";
        var other = edit.Expense! with { DraftId = Guid.NewGuid(), Business = "İkinci servis" };
        using var created = await d.Tablet.PostAsJsonAsync(list, new ExpenseConfirmation(other));
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var second = (await created.Content.ReadFromJsonAsync<ExpenseResult>())!.Saved!;
        var path = $"{d.Path}/edit";
        var problem = await Problem(await d.Phone.PostAsJsonAsync(path, new EditConfirmation(Guid.NewGuid(), edit)),
            HttpStatusCode.Conflict, "duplicate_changed");
        var preview = problem.GetProperty("preview").Deserialize<EditPreview>(JsonSerializerOptions.Web)!;
        Assert.Equal(second.Id, preview.Previous!.Id);
        Assert.Equal(other, preview.Previous.Expense);
        Assert.False(string.IsNullOrWhiteSpace(preview.ConfirmationToken));
        Assert.Equal(d.Row, await d.Tablet.GetFromJsonAsync<ExpenseView>(d.Detail));
        var confirm = new EditConfirmation(Guid.NewGuid(), edit, second.Id, preview.ConfirmationToken);
        Assert.True((await Success(await d.Phone.PostAsJsonAsync(path, confirm))).Applied);
        var items = (await d.Tablet.GetFromJsonAsync<ExpenseList>(list))!.Items;
        Assert.Equal(2, items.Count);
        Assert.Contains(second, items);
        Assert.Contains(d.Row with { Version = 2, Input = edit.Expense! }, items);
    });

    [Fact]
    public Task CompetingEditsAndDeletes() => WithDevices(async d =>
    {
        var edit = $"{d.Path}/edit";
        var delete = $"{d.Path}/delete";
        var old = new DeleteConfirmation(Guid.NewGuid(), 1, true);
        await Problem(await d.Phone.PostAsJsonAsync(delete, old with { ConfirmDelete = false }),
            HttpStatusCode.BadRequest, "invalid_request");
        Assert.True((await Success(await d.Tablet.PostAsJsonAsync(edit,
            new EditConfirmation(Guid.NewGuid(), d.Edit(210000))))).Applied);
        var pending = d.Edit(220000);
        foreach (var response in new[]
        {
            await d.Phone.PostAsJsonAsync($"{d.Path}/preview", pending),
            await d.Phone.PostAsJsonAsync(edit, new EditConfirmation(Guid.NewGuid(), pending)),
            await d.Phone.PostAsJsonAsync(delete, old)
        })
        {
            var problem = await Problem(response, HttpStatusCode.Conflict, "version_conflict");
            var current = problem.GetProperty("current").Deserialize<PaymentSnapshot>(JsonSerializerOptions.Web);
            Assert.Equal(new PaymentSnapshot(d.Row.Id, 2, d.Edit(210000).Expense, null), current);
        }
        var renewed = pending with { Version = 2 };
        Assert.NotNull((await Success(await d.Phone.PostAsJsonAsync($"{d.Path}/preview", renewed))).Preview);
        Assert.True((await Success(await d.Phone.PostAsJsonAsync(edit,
            new EditConfirmation(Guid.NewGuid(), renewed)))).Applied);
        var row = await d.Tablet.GetFromJsonAsync<ExpenseView>(d.Detail);
        Assert.Equal(220000, row!.Input.AmountCents);
        Assert.Equal(3, row.Version);
        var confirm = new DeleteConfirmation(Guid.NewGuid(), row.Version, true);
        Assert.True((await Success(await d.Tablet.PostAsJsonAsync(delete, confirm))).Applied);
        Assert.True((await Success(await d.Tablet.PostAsJsonAsync(delete, confirm))).Replayed);
        await Problem(await d.Phone.GetAsync(d.Detail), HttpStatusCode.Gone, "deleted");
        await Problem(await d.Phone.PostAsJsonAsync(edit, new EditConfirmation(Guid.NewGuid(), renewed)),
            HttpStatusCode.Gone, "deleted");
        await Problem(await d.Phone.PostAsJsonAsync(delete, old), HttpStatusCode.Gone, "deleted");
        var path = $"transactions/vehicles/{d.Vehicle}/expenses";
        await Problem(await d.Phone.PostAsJsonAsync(path, new ExpenseConfirmation(d.Row.Input)),
            HttpStatusCode.Conflict, "draft_conflict");
        Assert.Empty((await d.Phone.GetFromJsonAsync<ExpenseList>(path))!.Items);
    });

    [Fact]
    public Task RejectsCrossAccountAndVehicle() => WithDevices(async d =>
    {
        async Task Denied(HttpClient client, Guid vehicle, HttpStatusCode status, string code)
        {
            var root = $"transactions/vehicles/{vehicle}";
            var path = $"{root}/payments/{d.Row.Id}";
            await Problem(await client.GetAsync($"{root}/expenses/{d.Row.Id}"), status, code);
            await Problem(await client.PostAsJsonAsync($"{path}/preview", d.Edit(220000)), status, code);
            await Problem(await client.PostAsJsonAsync($"{path}/edit",
                new EditConfirmation(Guid.NewGuid(), d.Edit(220000))), status, code);
            await Problem(await client.PostAsJsonAsync($"{path}/delete",
                new DeleteConfirmation(Guid.NewGuid(), 1, true)), status, code);
        }
        await Denied(d.Anonymous, d.Vehicle, HttpStatusCode.Unauthorized, "session_invalid");
        await Denied(d.Foreign, d.Vehicle, HttpStatusCode.NotFound, "not_found");
        await Denied(d.Phone, d.Other, HttpStatusCode.NotFound, "not_found");
        Assert.Equal(d.Row, await d.Tablet.GetFromJsonAsync<ExpenseView>(d.Detail));
        Assert.True((await Success(await d.Phone.PostAsJsonAsync($"{d.Path}/delete",
            new DeleteConfirmation(Guid.NewGuid(), 1, true)))).Applied);
        await Denied(d.Foreign, d.Vehicle, HttpStatusCode.NotFound, "not_found");
        await Denied(d.Phone, d.Other, HttpStatusCode.NotFound, "not_found");
    });
}
