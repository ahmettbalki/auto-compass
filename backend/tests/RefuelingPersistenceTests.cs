using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class RefuelingPersistenceTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task MigrationPreservesVehiclesAndWorksWithoutGarageTables()
    {
        await using var garage = fixture.Garage();
        var vehicle = await new GarageService(garage, new GarageClock())
            .FindAsync(fixture.ExistingOwner, fixture.ExistingVehicle, default);
        Assert.Equal(48000, vehicle!.Odometer);
        await using var db = fixture.Open();
        Assert.Empty(await db.Database.GetPendingMigrationsAsync());
        Assert.False(db.Database.HasPendingModelChanges());
        var connection = new Npgsql.NpgsqlConnectionStringBuilder(db.Database.GetConnectionString())
            { Database = "transactions_only" };
        await using var empty = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(connection.ConnectionString).Options);
        await empty.Database.MigrateAsync();
        Assert.Empty(await empty.Drafts.ToListAsync());
        Assert.Empty(await empty.Payments.ToListAsync());
        Assert.Empty(await empty.Refuelings.ToListAsync());
    }
}
