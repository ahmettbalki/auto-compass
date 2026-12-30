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
    private static Payment Row(Guid owner, Guid vehicle, int day, long? km, bool fuel) => new()
    {
        Draft = new() { AccountId = owner, DraftId = Guid.NewGuid() },
        VehicleId = vehicle, Date = new(2026, 12, day), Amount = 1250.50m, Odometer = km,
        Expense = fuel ? null : new() { Category = "maintenance" },
        Refueling = fuel ? new()
        {
            FuelType = "Benzin", Liters = 25.001m, Station = "İzmir", StationKey = "İZMİR", Tank = "full"
        } : null
    };

    [Fact]
    public async Task ExcludesSelfFromDuplicates()
    {
        await using var db = fixture.Open();
        var history = new PaymentHistory(db);
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        var fuel = Row(owner, vehicle, 10, null, true);
        var expense = Row(owner, vehicle, 10, null, false);
        db.AddRange(fuel, expense);
        await db.SaveChangesAsync();
        var f = new RefuelingInput(fuel.Draft.DraftId, fuel.Date, "Benzin", 25001, 125050, " izmir ");
        var e = new ExpenseInput(expense.Draft.DraftId, expense.Date, "maintenance", 125050);
        Assert.Null(await history.Duplicate(owner, vehicle, f, fuel.Id, default));
        Assert.Null(await history.Duplicate(owner, vehicle, e, expense.Id, default));
        var otherFuel = Row(owner, vehicle, 10, null, true);
        var otherExpense = Row(owner, vehicle, 10, null, false);
        db.AddRange(otherFuel, otherExpense);
        await db.SaveChangesAsync();
        Assert.Equal(fuel.Id, (await history.Duplicate(owner, vehicle, f, otherFuel.Id, default))!.Id);
        Assert.Equal(expense.Id, (await history.Duplicate(owner, vehicle, e, otherExpense.Id, default))!.Id);
        Assert.Null(await history.Duplicate(owner, vehicle, f with { Milliliters = 25000 }, fuel.Id, default));
        Assert.Null(await history.Duplicate(owner, vehicle, e with { Category = "repair" }, expense.Id, default));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task RecomputeReadingsAcrossTypes(bool fuel)
    {
        await using var db = fixture.Open();
        var history = new PaymentHistory(db);
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        var moving = Row(owner, vehicle, 13, 48250, fuel);
        db.AddRange(moving, Row(owner, vehicle, 10, 48000, !fuel), Row(owner, vehicle, 10, 47900, fuel),
            Row(owner, vehicle, 16, 48500, !fuel), Row(owner, vehicle, 16, 48600, fuel),
            Row(owner, vehicle, 15, null, !fuel));
        await db.SaveChangesAsync();
        Task<bool> Fits(int day, long? km) =>
            history.Fits(owner, vehicle, new(2026, 12, day), km, 47000, default, moving.Id);
        Assert.True(await Fits(14, 48000));
        Assert.True(await Fits(12, 48500));
        Assert.False(await Fits(14, 47999));
        Assert.False(await Fits(12, 48501));
        Assert.True(await Fits(10, 47000));
        Assert.False(await Fits(10, 46999));
        Assert.True(await Fits(16, 49000));
        Assert.False(await Fits(17, 48599));
        Assert.True(await Fits(17, null));
        Assert.Equal(48600, await history.Current(owner, vehicle, 47000, default));
    }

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
