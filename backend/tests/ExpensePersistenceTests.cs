using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class ExpensePersistenceTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task UpgradePreservesExistingFuelPayment()
    {
        await using var source = fixture.Open();
        var connection = new Npgsql.NpgsqlConnectionStringBuilder(source.Database.GetConnectionString())
            { Database = "expense_upgrade" };
        await using var db = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(connection.ConnectionString).Options);
        await db.GetService<IMigrator>().MigrateAsync("20261227220429_InitialTransactions");
        var id = Guid.CreateVersion7();
        var key = Guid.CreateVersion7();
        var owner = fixture.ExistingOwner;
        var vehicle = fixture.ExistingVehicle;
        var day = new DateOnly(2026, 12, 10);
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "TransactionDrafts" ("Id","AccountId","DraftId") VALUES ({key},{owner},{key})""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Payments" ("Id","TransactionDraftId","VehicleId","Date","Amount") VALUES ({id},{key},{vehicle},{day},1250)""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Refuelings" ("PaymentId","FuelType","Liters","StationKey","Tank") VALUES ({id},'Benzin',25,'','unknown')""");
        await db.Database.MigrateAsync();
        Assert.Empty(await db.Expenses.ToListAsync());
        var payment = Assert.Single(await db.Payments.Include(x => x.Refueling).ToListAsync());
        Assert.Equal(id, payment.Id);
        Assert.Equal(1250m, payment.Amount);
        Assert.Equal(25m, payment.Refueling!.Liters);
    }
}
