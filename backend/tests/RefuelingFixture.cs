using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using System.Security.Cryptography;
using Testcontainers.PostgreSql;
using Xunit;

[CollectionDefinition("Refueling database")]
public sealed class RefuelingCollection : ICollectionFixture<RefuelingFixture> { }

public sealed class RefuelingFixture : IAsyncLifetime
{
    public IDataProtectionProvider Protection { get; } = new EphemeralDataProtectionProvider();
    private readonly PostgreSqlContainer database = new PostgreSqlBuilder("postgres:18")
        .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24))).Build();
    public TransactionsDbContext Open() => new(new DbContextOptionsBuilder<TransactionsDbContext>()
        .UseNpgsql(database.GetConnectionString()).Options);
    public GarageDbContext Garage() => new(new DbContextOptionsBuilder<GarageDbContext>()
        .UseNpgsql(database.GetConnectionString()).Options);
    public Guid ExistingOwner { get; } = Guid.CreateVersion7();
    public Guid ExistingVehicle { get; private set; }

    public async Task<Guid> Vehicle(Guid owner)
    {
        await using var garage = Garage();
        var result = await new GarageService(garage, new GarageClock()).CreateAsync(owner,
            GarageExample.Request() with { Brand = "Renault", Model = "Clio", Odometer = 48000 }, default);
        return result.Vehicle!.Id;
    }

    public async Task InitializeAsync()
    {
        await database.StartAsync();
        await using var garage = Garage();
        await garage.Database.MigrateAsync();
        ExistingVehicle = await Vehicle(ExistingOwner);
        await using var db = Open();
        await db.Database.MigrateAsync();
    }

    public async Task DisposeAsync() => await database.DisposeAsync();
}
