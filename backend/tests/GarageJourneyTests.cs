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
using Testcontainers.PostgreSql;
using Xunit;

[CollectionDefinition("Garage database")]
public sealed class GarageCollection : ICollectionFixture<GarageFixture> { }

public sealed class GarageFixture : IAsyncLifetime
{
    private readonly PostgreSqlContainer database = new PostgreSqlBuilder("postgres:18")
        .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24))).Build();
    public GarageDbContext Open() => new(new DbContextOptionsBuilder<GarageDbContext>()
        .UseNpgsql(database.GetConnectionString()).Options);
    public async Task InitializeAsync()
    {
        await database.StartAsync();
        await using var db = Open();
        await db.Database.MigrateAsync();
    }
    public async Task DisposeAsync() => await database.DisposeAsync();
}

internal sealed class GarageClock : TimeProvider
{
    public override DateTimeOffset GetUtcNow() => new(2026, 12, 23, 12, 0, 0, TimeSpan.Zero);
}

internal static class GarageExample
{
    public static CreateVehicleRequest Request(Guid? id = null) =>
        new(id ?? Guid.NewGuid(), " Toyota ", "Corolla", 2020, "Benzin", null, null, null,
            new DateOnly(2020, 6, 15), 85000050, 50000);
}

public sealed class GarageValidationTests
{
    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("  ")]
    public void DesignTimeRequiresExplicitConnection(string? connection)
    {
        var factory = new GarageDesignTimeFactory(connection);
        var error = Assert.Throws<InvalidOperationException>(() => factory.CreateDbContext([]));
        Assert.Contains("ConnectionStrings__App", error.Message);
    }

    [Fact]
    public async Task InvalidBoundaryValuesCannotCreateVehicle()
    {
        await using var db = new GarageDbContext(new DbContextOptionsBuilder<GarageDbContext>().Options);
        var service = new GarageService(db, new GarageClock());
        var valid = GarageExample.Request();
        var invalid = new[]
        {
            valid with { Brand = " " }, valid with { Model = null },
            valid with { FuelType = "" }, valid with { ModelYear = 1885 },
            valid with { ModelYear = 2028 }, valid with { PurchasedOn = new DateOnly(2026, 12, 24) },
            valid with { PriceCents = 0 }, valid with { PriceCents = -1 },
            valid with { Odometer = -1 },
            valid with { RequestId = Guid.Empty }
        };
        foreach (var input in invalid)
            Assert.Equal("invalid_vehicle", (await service.CreateAsync(Guid.NewGuid(), input, default)).Error);
    }
}

[Collection("Garage database")]
[Trait("Category", "Integration")]
public sealed class GarageSchemaTests(GarageFixture fixture)
{
    [Fact]
    public async Task OneVehicleHasOnePersistedPurchase()
    {
        var owner = Guid.NewGuid();
        await using (var db = fixture.Open())
        {
            var result = await new GarageService(db, new GarageClock())
                .CreateAsync(owner, GarageExample.Request(), default);
            Assert.True(result.Created);
            Assert.Equal("Toyota", result.Vehicle!.Brand);
        }
        await using (var db = fixture.Open())
        {
            var vehicles = await new GarageService(db, new GarageClock()).ListAsync(owner, default);
            var vehicle = Assert.Single(vehicles);
            Assert.Equal(85000050, vehicle.PriceCents);
            Assert.Equal(50000, vehicle.Odometer);
            Assert.Equal(1, await db.Purchases.CountAsync(x => x.VehicleId == vehicle.Id));
        }
    }

    [Fact]
    public async Task ValidYearDatePriceAndOdometerBoundariesPersist()
    {
        var owner = Guid.NewGuid();
        await using var db = fixture.Open();
        var service = new GarageService(db, new GarageClock());
        var oldest = GarageExample.Request() with
        {
            ModelYear = 1886, PurchasedOn = new DateOnly(2026, 12, 23),
            PriceCents = 1, Odometer = 0
        };
        var nextYear = GarageExample.Request() with { ModelYear = 2027 };
        var first = await service.CreateAsync(owner, oldest, default);
        var second = await service.CreateAsync(owner, nextYear, default);
        Assert.True(first.Created);
        Assert.True(second.Created);
        Assert.Equal(1, first.Vehicle!.PriceCents);
        Assert.Equal(0, first.Vehicle.Odometer);
        Assert.Equal(2, (await service.ListAsync(owner, default)).Count);
    }
}

[Collection("Garage database")]
[Trait("Category", "Integration")]
public sealed class GarageRetryTests(GarageFixture fixture)
{
    [Fact]
    public async Task ConcurrentAndRepeatedSubmissionReturnsOneVehicle()
    {
        var owner = Guid.NewGuid();
        var input = GarageExample.Request();
        async Task<GarageCreateResult> Submit()
        {
            await using var db = fixture.Open();
            return await new GarageService(db, new GarageClock()).CreateAsync(owner, input, default);
        }
        var results = await Task.WhenAll(Submit(), Submit());
        Assert.Single(results, x => x.Created);
        Assert.Equal(results[0].Vehicle!.Id, results[1].Vehicle!.Id);
        var again = await Submit();
        Assert.False(again.Created);
        Assert.Equal(results[0].Vehicle!.Id, again.Vehicle!.Id);
        await using var db = fixture.Open();
        Assert.Equal(1, await db.Vehicles.CountAsync(x => x.AccountId == owner));
        Assert.Equal(1, await db.Purchases.CountAsync(x => x.VehicleId == again.Vehicle.Id));
        var conflict = await new GarageService(db, new GarageClock()).CreateAsync(owner,
            input with { PriceCents = input.PriceCents + 1 }, default);
        Assert.Equal("request_conflict", conflict.Error);
    }
}

[Collection("Garage database")]
[Trait("Category", "Integration")]
public sealed class GarageAccessTests(GarageFixture fixture)
{
    [Fact]
    public async Task ListAndFindNeverExposeOtherOwnersVehicle()
    {
        var owner = Guid.NewGuid();
        var foreign = Guid.NewGuid();
        await using var db = fixture.Open();
        var service = new GarageService(db, new GarageClock());
        var created = await service.CreateAsync(owner, GarageExample.Request(), default);
        Assert.Empty(await service.ListAsync(foreign, default));
        Assert.Null(await service.FindAsync(foreign, created.Vehicle!.Id, default));
        Assert.Equal(created.Vehicle.Id, (await service.FindAsync(owner, created.Vehicle.Id, default))!.Id);
    }

    [Fact]
    public async Task HttpsApiRejectsAnonymousAndForeignAccount()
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
        var mailbox = new AccessTests.Mailbox();
        builder.Services.AddSingleton<IVerificationSender>(mailbox);
        await using var app = builder.Build();
        await using var scope = app.Services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<IdentityDbContext>().Database.MigrateAsync();
        app.UseGarage();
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

        var owner = await SignIn($"garage-{Guid.NewGuid():N}@example.com");
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner.AccessToken);
        var input = GarageExample.Request();
        var purchases = await databaseContext.Purchases.CountAsync();
        foreach (var field in new[] { "brand", "model", "modelYear", "fuelType", "purchasedOn", "priceCents", "odometer" })
        {
            var body = JsonSerializer.SerializeToNode(input, JsonSerializerOptions.Web)!.AsObject();
            Assert.True(body.Remove(field));
            using var invalid = await client.PostAsJsonAsync("garage/vehicles", body);
            Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
            Assert.False(await databaseContext.Vehicles.AnyAsync(v => v.AccountId == owner.AccountId));
            Assert.Equal(purchases, await databaseContext.Purchases.CountAsync());
        }
        using var zero = await client.PostAsJsonAsync("garage/vehicles", GarageExample.Request() with { Odometer = 0 });
        Assert.Equal(HttpStatusCode.Created, zero.StatusCode);
        Assert.Equal(0, (await zero.Content.ReadFromJsonAsync<VehicleView>())!.Odometer);
        using var create = await client.PostAsJsonAsync("garage/vehicles", input);
        Assert.Equal(HttpStatusCode.Created, create.StatusCode);
        var vehicle = (await create.Content.ReadFromJsonAsync<VehicleView>())!;
        Assert.Equal(85000050, vehicle.PriceCents);
        var foreign = await SignIn($"garage-{Guid.NewGuid():N}@example.com");
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", foreign.AccessToken);
        Assert.Empty((await client.GetFromJsonAsync<VehicleView[]>("garage/vehicles"))!);
        Assert.Equal(HttpStatusCode.NotFound,
            (await client.GetAsync($"garage/vehicles/{vehicle.Id}")).StatusCode);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner.AccessToken);
        Assert.Equal(vehicle.Id,
            (await client.GetFromJsonAsync<VehicleView>($"garage/vehicles/{vehicle.Id}"))!.Id);
    }
}

[Collection("Garage database")]
[Trait("Category", "Integration")]
public sealed class GarageJourneyTests(GarageFixture fixture)
{
    [Fact]
    public async Task TwoDevicesSeeSameVehicleAfterRefresh()
    {
        var owner = Guid.NewGuid();
        await using var first = fixture.Open();
        await using var second = fixture.Open();
        var input = GarageExample.Request();
        var made = await new GarageService(first, new GarageClock()).CreateAsync(owner, input, default);
        var refreshed = await new GarageService(second, new GarageClock()).ListAsync(owner, default);
        Assert.Equal(made.Vehicle!.Id, Assert.Single(refreshed).Id);
    }
}
