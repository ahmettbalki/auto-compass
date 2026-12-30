using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class PaymentChangePersistenceTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task UpgradeKeepsBothPaymentsAndDrafts()
    {
        await using var source = fixture.Open();
        var connection = new Npgsql.NpgsqlConnectionStringBuilder(source.Database.GetConnectionString())
            { Database = "change_upgrade" };
        await using var db = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(connection.ConnectionString).Options);
        await db.GetService<IMigrator>().MigrateAsync("20261229113331_AddExpenses");
        var owner = fixture.ExistingOwner;
        var vehicle = fixture.ExistingVehicle;
        var day = new DateOnly(2026, 12, 10);
        var ids = new[] { Guid.CreateVersion7(), Guid.CreateVersion7() };
        foreach (var id in ids)
        {
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"""INSERT INTO "TransactionDrafts" ("Id","AccountId","DraftId") VALUES ({id},{owner},{id})""");
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"""INSERT INTO "Payments" ("Id","TransactionDraftId","VehicleId","Date","Amount") VALUES ({id},{id},{vehicle},{day},1250.50)""");
        }
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Refuelings" ("PaymentId","FuelType","Liters","StationKey","Tank") VALUES ({ids[0]},'Benzin',25,'','unknown')""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Expenses" ("PaymentId","Category") VALUES ({ids[1]},'maintenance')""");
        await db.Database.MigrateAsync();
        var rows = await db.Payments.Include(p => p.Expense).Include(p => p.Refueling)
            .OrderBy(p => p.Sequence).ToListAsync();
        Assert.Equal(ids, rows.Select(p => p.Id));
        Assert.All(rows, p => { Assert.Equal(1, p.Version); Assert.Equal(1250.50m, p.Amount); });
        Assert.Equal(25m, rows[0].Refueling!.Liters);
        Assert.Equal("maintenance", rows[1].Expense!.Category);
        await using var garage = fixture.Garage();
        var clock = new GarageClock();
        var service = new ExpenseService(db, new GarageService(garage, clock), clock, fixture.Protection);
        var input = new ExpenseInput(ids[1], day, "maintenance", 125050);
        Assert.Equal(ids[1], (await service.SaveAsync(owner, vehicle, new(input), default)).Saved!.Id);
        Assert.Equal(2, await db.Payments.CountAsync());
    }
}
