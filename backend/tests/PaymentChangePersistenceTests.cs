using System.Data.Common;
using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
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

    private readonly Guid owner = Guid.NewGuid();
    private readonly GarageClock clock = new();

    private async Task<Payment> Seed(bool fuel = false)
    {
        await using var garage = fixture.Garage();
        var car = await new GarageService(garage, clock).CreateAsync(owner,
            GarageExample.Request() with { PriceCents = 85000000, Odometer = 48000 }, default);
        var row = Row(owner, car.Vehicle!.Id, 10, 48100, fuel);
        if (!fuel) row.Amount = 2400m;
        await using var db = fixture.Open();
        db.Add(row);
        await db.SaveChangesAsync();
        return row;
    }

    private static ExpenseInput Input(Payment row, long cents = 210000) =>
        new(row.Draft.DraftId, row.Date, "maintenance", cents);

    private async Task<PaymentChangeResult> Run(Func<PaymentChangeService, Task<PaymentChangeResult>> action)
    {
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        return await action(new(db, new GarageService(garage, clock), clock, fixture.Protection));
    }

    private Task<PaymentChangeResult> Edit(Payment row, EditConfirmation command) =>
        Run(s => s.EditAsync(owner, row.VehicleId, row.Id, command, default));

    private Task<PaymentChangeResult> Delete(Payment row, DeleteConfirmation command) =>
        Run(s => s.DeleteAsync(owner, row.VehicleId, row.Id, command, default));

    private async Task<HistorySnapshot> History(Payment row, HistorySelection selection)
    {
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var reader = new TransactionHistoryReader(db, new GarageService(garage, clock), clock);
        return (await reader.ReadAsync(owner, row.VehicleId, selection, default))!;
    }

    private sealed class AfterFirstRead(Func<Task> action) : DbCommandInterceptor
    {
        public bool Ran { get; private set; }

        public override async ValueTask<DbDataReader> ReaderExecutedAsync(
            DbCommand command, CommandExecutedEventData eventData, DbDataReader result,
            CancellationToken cancellationToken = default)
        {
            if (!Ran)
            {
                Ran = true;
                await action();
            }
            return result;
        }
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ListAndOdometerShareSnapshotAcrossConcurrentDeletion(bool fuel)
    {
        var row = await Seed(fuel);
        // Commit the deletion on another connection after PostgreSQL has selected the list.
        var between = new AfterFirstRead(async () =>
            Assert.True((await Delete(row, new(Guid.NewGuid(), row.Version, true))).Applied));
        await using var source = fixture.Open();
        await using var db = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(source.Database.GetConnectionString()).AddInterceptors(between).Options);
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, clock);

        async Task<(Guid[] Ids, long Current)> Read()
        {
            if (fuel)
            {
                var fills = await new RefuelingService(db, reader, clock, fixture.Protection)
                    .ListAsync(owner, row.VehicleId, default);
                return (fills!.Items.Select(x => x.Id).ToArray(), fills.CurrentOdometer);
            }
            var expenses = await new ExpenseService(db, reader, clock, fixture.Protection)
                .ListAsync(owner, row.VehicleId, default);
            return (expenses!.Items.Select(x => x.Id).ToArray(), expenses.CurrentOdometer);
        }

        var before = await Read();
        Assert.True(between.Ran);
        Assert.Equal(row.Id, Assert.Single(before.Ids));
        Assert.Equal(48100, before.Current);
        var after = await Read();
        Assert.Empty(after.Ids);
        Assert.Equal(48000, after.Current);
    }

    [Fact]
    public async Task EditKeepsSequenceAndTotals()
    {
        var row = await Seed();
        await using var db = fixture.Open();
        var fuel = Row(owner, row.VehicleId, 10, null, true);
        db.Add(fuel);
        await db.SaveChangesAsync();
        Assert.True((await Edit(row, new(Guid.NewGuid(), new(1, Input(row))))).Applied);
        var snapshot = await History(row, new());
        Assert.Equal(new[] { fuel.Id, row.Id }, snapshot.Items.Select(x => x.Id));
        var sum = snapshot.Items.Sum(x => x.AmountCents) / 100m;
        Assert.Equal(3350.50m, sum);
        Assert.Equal(853350.50m, snapshot.Price + sum);
        var updated = await db.Payments.SingleAsync(x => x.Id == row.Id);
        Assert.Equal(row.Sequence, updated.Sequence);
        Assert.Equal(2, updated.Version);
        Assert.Null(updated.Odometer);
    }

    [Fact]
    public async Task MoveMonthAndCategory()
    {
        var row = await Seed();
        var input = Input(row) with { Date = new(2026, 11, 20), Category = "repair" };
        Assert.True((await Edit(row, new(Guid.NewGuid(), new(1, input)))).Applied);
        Assert.Empty((await History(row, new("month", "maintenance", "2026-12"))).Items);
        var item = Assert.Single((await History(row, new("month", "repair", "2026-11"))).Items);
        Assert.Equal(row.Id, item.Id);
        Assert.Equal(input.Date, item.Date);
        Assert.Equal(input.Category, item.Category);
    }

    [Fact]
    public async Task RetryAfterLaterChange()
    {
        var row = await Seed();
        var first = new EditConfirmation(Guid.NewGuid(), new(1, Input(row)));
        var attempts = await Task.WhenAll(Edit(row, first), Edit(row, first));
        Assert.All(attempts, x => Assert.True(x.Applied));
        Assert.Single(attempts, x => x.Replayed);
        var next = new PaymentEdit(2, Input(row, 220000));
        Assert.True((await Edit(row, new(Guid.NewGuid(), next))).Applied);
        Assert.True((await Edit(row, first)).Replayed);
        Assert.Equal("request_conflict", (await Edit(row, first with { Edit = next })).Error);
        var stale = await Delete(row, new(Guid.NewGuid(), 1, true));
        Assert.Equal("version_conflict", stale.Error);
        Assert.Equal(3, stale.Current!.Version);
        Assert.Equal(220000, stale.Current.Expense!.AmountCents);
        Assert.Equal(220000, Assert.Single((await History(row, new())).Items).AmountCents);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task OnlyOneWriterWins(bool delete)
    {
        var row = await Seed();
        var results = await Task.WhenAll(Edit(row, new(Guid.NewGuid(), new(1, Input(row)))),
            delete ? Delete(row, new(Guid.NewGuid(), 1, true))
                : Edit(row, new(Guid.NewGuid(), new(1, Input(row, 220000)))));
        Assert.Single(results, x => x.Applied);
        var rejected = Assert.Single(results, x => !x.Applied);
        Assert.Equal(delete && results[1].Applied ? "deleted" : "version_conflict", rejected.Error);
        await using var db = fixture.Open();
        Assert.Equal(1, await db.Changes.CountAsync(x => x.PaymentId == row.Id));
    }

    [Fact]
    public async Task DeleteLastAndReplayCreation()
    {
        var row = await Seed();
        var cmd = new DeleteConfirmation(Guid.NewGuid(), 1, true);
        Assert.Equal("invalid_request", (await Delete(row, cmd with { ConfirmDelete = false })).Error);
        Assert.True((await Delete(row, cmd)).Applied);
        Assert.True((await Delete(row, cmd)).Replayed);
        Assert.Equal(new PaymentChangeResult("deleted"), await Edit(row, new(Guid.NewGuid(), new(1, Input(row)))));
        await using var db = fixture.Open();
        Assert.False(await db.Expenses.AnyAsync(x => x.PaymentId == row.Id));
        await using var garage = fixture.Garage();
        var service = new ExpenseService(db, new GarageService(garage, clock), clock, fixture.Protection);
        var replay = await service.SaveAsync(owner, row.VehicleId,
            new(Input(row, 240000) with { Odometer = 48100 }), default);
        Assert.Equal("draft_conflict", replay.Error);
        var snapshot = await History(row, new("lifetime"));
        Assert.False(snapshot.HasPayments);
        Assert.Empty(snapshot.Items);
        Assert.Equal(850000m, snapshot.Price);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task FailureBeforeCommitRollsBackPaymentDetailAndReceipt(bool delete)
    {
        var row = await Seed();
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new PaymentChangeService(db, new GarageService(garage, clock), clock, fixture.Protection);
        db.SavedChanges += (_, _) => throw new InvalidOperationException("Simulated failure after SQL");
        var error = await Assert.ThrowsAsync<InvalidOperationException>(() => delete
            ? service.DeleteAsync(owner, row.VehicleId, row.Id, new(Guid.NewGuid(), 1, true), default)
            : service.EditAsync(owner, row.VehicleId, row.Id,
                new(Guid.NewGuid(), new(1, Input(row) with { Category = "repair" })), default));
        Assert.Equal("Simulated failure after SQL", error.Message);
        await using var read = fixture.Open();
        var stored = await read.Payments.Include(x => x.Expense).SingleAsync(x => x.Id == row.Id);
        Assert.Equal(1, stored.Version);
        Assert.Equal(2400m, stored.Amount);
        Assert.Equal("maintenance", stored.Expense!.Category);
        Assert.False(await read.Changes.AnyAsync(x => x.PaymentId == row.Id));
    }

    [Fact]
    public async Task OwnerVehicleTypeAndDraftCannotChange()
    {
        var row = await Seed();
        var other = await fixture.Vehicle(owner);
        var command = new EditConfirmation(Guid.NewGuid(), new(1, Input(row)));
        var missing = new PaymentChangeResult("not_found");
        Assert.Equal(missing, await Run(s => s.EditAsync(Guid.NewGuid(), row.VehicleId, row.Id, command, default)));
        Assert.Equal(missing, await Run(s => s.DeleteAsync(owner, other, row.Id, new(Guid.NewGuid(), 1, true), default)));
        Assert.Equal("invalid_request", (await Edit(row, new(Guid.NewGuid(),
            new(1, Input(row) with { DraftId = Guid.NewGuid() })))).Error);
        var wrong = new RefuelingInput(row.Draft.DraftId, row.Date, "Benzin", 1, 1);
        Assert.Equal("invalid_request", (await Edit(row, new(Guid.NewGuid(), new(1, Refueling: wrong)))).Error);
        Assert.True((await Delete(row, new(Guid.NewGuid(), 1, true))).Applied);
        Assert.Equal(missing, await Run(s => s.EditAsync(owner, other, row.Id, command, default)));
        Assert.Equal(missing, await Run(s => s.EditAsync(Guid.NewGuid(), row.VehicleId, row.Id, command, default)));
    }

    [Fact]
    public async Task PreviewDoesNotWriteAndStaleDuplicateNeedsFreshConfirmation()
    {
        var row = await Seed();
        await using var db = fixture.Open();
        var other = Row(owner, row.VehicleId, 10, null, false);
        db.Add(other);
        await db.SaveChangesAsync();
        var edit = new PaymentEdit(1, Input(row, 125050));
        var preview = await Run(s => s.PreviewAsync(owner, row.VehicleId, row.Id, edit, default));
        Assert.Equal(other.Id, preview.Preview!.Previous!.Id);
        Assert.False(await db.Changes.AnyAsync(x => x.PaymentId == row.Id));
        Assert.Equal(2400m, (await db.Payments.SingleAsync(x => x.Id == row.Id)).Amount);
        var confirmation = new EditConfirmation(Guid.NewGuid(), edit, other.Id, preview.Preview.ConfirmationToken);
        Assert.Equal("duplicate_changed", (await Edit(row, confirmation with
        {
            Edit = new(1, edit.Expense! with { Business = "Yeni" })
        })).Error);
        Assert.True((await Edit(other, new(Guid.NewGuid(),
            new(1, Input(other, 125050) with { Description = "Yeni" })))).Applied);
        var rejected = await Edit(row, confirmation);
        Assert.Equal("duplicate_changed", rejected.Error);
        Assert.Equal(2, rejected.Preview!.Previous!.Version);
        Assert.True((await Edit(row, confirmation with
        {
            RequestId = Guid.NewGuid(), ConfirmationToken = rejected.Preview.ConfirmationToken
        })).Applied);
        var snapshot = await History(row, new());
        Assert.Equal(2, snapshot.Items.Count);
        Assert.All(snapshot.Items, x => Assert.Equal(125050, x.AmountCents));
    }

    [Fact]
    public async Task FuelEditRechecksNeighborsAndKeepsPaidAmount()
    {
        var row = await Seed(true);
        var input = new RefuelingInput(row.Draft.DraftId, row.Date, "Benzin", 25000, 125050,
            "  ", 48500, 500000, "partial");
        var edit = new PaymentEdit(1, Refueling: input);
        var preview = await Run(s => s.PreviewAsync(owner, row.VehicleId, row.Id, edit, default));
        Assert.Equal("125000", preview.Preview!.CalculatedCents);
        await using var db = fixture.Open();
        var next = Row(owner, row.VehicleId, 12, 48400, false);
        db.Add(next);
        await db.SaveChangesAsync();
        Assert.Equal("invalid_odometer", (await Edit(row, new(Guid.NewGuid(), edit))).Error);
        var corrected = new PaymentEdit(1, Refueling: input with { Odometer = 48300, Date = next.Date });
        Assert.True((await Edit(row, new(Guid.NewGuid(), corrected))).Applied);
        var updated = await db.Payments.AsNoTracking().Include(x => x.Refueling).SingleAsync(x => x.Id == row.Id);
        Assert.Equal(1250.50m, updated.Amount);
        Assert.Equal(25m, updated.Refueling!.Liters);
        Assert.Equal(50m, updated.Refueling.UnitPrice);
        Assert.Null(updated.Refueling.Station);
        Assert.Equal("", updated.Refueling.StationKey);
        Assert.Equal("partial", updated.Refueling.Tank);
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, clock);
        var fuel = new RefuelingService(db, reader, clock, fixture.Protection);
        var expenses = new ExpenseService(db, reader, clock, fixture.Protection);
        async Task CheckBoth(long km)
        {
            Assert.Equal(km, (await expenses.ListAsync(owner, row.VehicleId, default))!.CurrentOdometer);
            Assert.Equal(km, (await fuel.ListAsync(owner, row.VehicleId, default))!.CurrentOdometer);
        }
        await CheckBoth(48400);
        Assert.True((await Delete(next, new(Guid.NewGuid(), 1, true))).Applied);
        await CheckBoth(48300);
        Assert.True((await Edit(row, new(Guid.NewGuid(), new(2, Refueling: input with { Odometer = null })))).Applied);
        await CheckBoth(48000);
        Assert.True((await Delete(row, new(Guid.NewGuid(), 3, true))).Applied);
        Assert.False(await db.Refuelings.AnyAsync(x => x.PaymentId == row.Id));
        var original = new RefuelingInput(row.Draft.DraftId, row.Date, "Benzin", 25001, 125050, "İzmir", 48100, null, "full");
        Assert.Equal("draft_conflict", (await fuel.SaveAsync(owner, row.VehicleId, new(original), default)).Error);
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
