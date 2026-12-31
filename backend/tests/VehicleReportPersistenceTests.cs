using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;
using AutoCompass.Garage;
using AutoCompass.Reports;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class VehicleReportPersistenceTests(RefuelingFixture fixture)
{
    private readonly GarageClock clock = new();

    private static Payment Fill(Guid owner, Guid vehicle, DateOnly date, long? km, decimal liters, string tank = "full") =>
        new()
        {
            Draft = new() { AccountId = owner, DraftId = Guid.NewGuid() },
            VehicleId = vehicle, Date = date, Amount = liters * 50m, Odometer = km,
            Refueling = new() { FuelType = "Benzin", Liters = liters, StationKey = "", Tank = tank }
        };

    private sealed class BetweenReads(Func<Task> action) : DbCommandInterceptor
    {
        private bool ran;
        public override async ValueTask<DbDataReader> ReaderExecutedAsync(DbCommand command,
            CommandExecutedEventData eventData, DbDataReader result, CancellationToken cancellationToken = default)
        {
            if (!ran)
            {
                ran = true;
                await action();
            }
            return result;
        }
    }

    [Fact]
    public async Task ConcurrentDeleteSnapshot()
    {
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        await using var source = fixture.Open();
        var payment = Fill(owner, vehicle, new(2026, 12, 1), 48000, 30);
        source.Add(payment);
        await source.SaveChangesAsync();
        var between = new BetweenReads(async () =>
        {
            source.Remove(payment);
            await source.SaveChangesAsync();
        });
        await using var db = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(source.Database.GetConnectionString()).AddInterceptors(between).Options);
        await using var garage = fixture.Garage();
        var reader = new TransactionHistoryReader(db, new GarageService(garage, clock), clock);
        var before = await reader.ReadReportAsync(owner, vehicle, new(), default);
        Assert.Equal(payment.Id, Assert.Single(before!.Items).Id);
        Assert.Equal(30000, Assert.Single(before.Fills).Milliliters);
        var after = await reader.ReadReportAsync(owner, vehicle, new(), default);
        Assert.Empty(after!.Items);
        Assert.Empty(after.Fills);
    }

    [Fact]
    public async Task SameDayOriginalSequence()
    {
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var reader = new TransactionHistoryReader(db, new GarageService(garage, clock), clock);
        var date = new DateOnly(2026, 12, 1);
        var first = Fill(owner, vehicle, date, 48000, 30);
        var last = Fill(owner, vehicle, date, 48500, 35);
        db.Add(first);
        await db.SaveChangesAsync();
        db.Add(last);
        await db.SaveChangesAsync();
        var result = await reader.ReadReportAsync(owner, vehicle, new(), default);
        Assert.Equal(new[] { first.Id, last.Id }, result!.Fills.Select(x => x.Id));
        var history = await reader.ReadAsync(owner, vehicle, new(), default);
        Assert.Equal(new[] { last.Id, first.Id }, history!.Items.Select(x => x.Id));
        Assert.Empty(history.Fills);
    }

    [Fact]
    public async Task PeriodTotalsMatchHistory()
    {
        var owner = Guid.NewGuid();
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new GarageService(garage, clock);
        var car = await service.CreateAsync(owner,
            GarageExample.Request() with { PriceCents = 85000000, Odometer = 48000 }, default);
        var vehicle = car.Vehicle!.Id;
        var reader = new TransactionHistoryReader(db, service, clock);
        db.AddRange(Fill(owner, vehicle, new(2026, 12, 2), 48000, 30),
            Fill(owner, vehicle, new(2026, 12, 8), null, 10, "partial"),
            Fill(owner, vehicle, new(2026, 12, 16), 48500, 25),
            new Payment
            {
                Draft = new() { AccountId = owner, DraftId = Guid.NewGuid() },
                VehicleId = vehicle, Date = new(2026, 12, 10), Amount = 2400m,
                Expense = new() { Category = "maintenance" }
            });
        await db.SaveChangesAsync();
        foreach (var selection in new HistorySelection[] { new(), new("lifetime"),
                     new("range", From: "2020-06-15", To: "2026-12-23") })
        {
            var data = await reader.ReadReportAsync(owner, vehicle, selection, default);
            var report = VehicleReport.Create(vehicle, selection, data!);
            Assert.Equal("65000", report.PurchasedMilliliters);
            Assert.Equal("325000", report.Categories["fuel"]);
            Assert.Equal("240000", report.Categories["maintenance"]);
            Assert.Equal("565000", report.RunningCents);
            Assert.Equal(selection.Period == "lifetime" ? "85565000" : null, report.TotalCents);
            var history = await reader.ReadAsync(owner, vehicle, selection, default);
            Assert.Equal(HistoryReport.Create(vehicle, selection, history!).RunningCents, report.RunningCents);
        }
    }

    [Fact]
    public async Task CountByClosingDay()
    {
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var reader = new TransactionHistoryReader(db, new GarageService(garage, clock), clock);
        db.AddRange(Fill(owner, vehicle, new(2026, 11, 30), 48000, 30),
            Fill(owner, vehicle, new(2026, 12, 1), null, 10, "partial"),
            Fill(owner, vehicle, new(2026, 12, 4), 48500, 25));
        await db.SaveChangesAsync();
        async Task<VehicleReport> Read(string day)
        {
            var filter = new HistorySelection("range", From: day, To: day);
            var data = await reader.ReadReportAsync(owner, vehicle, filter, default);
            return VehicleReport.Create(vehicle, filter, data!);
        }
        Assert.Null((await Read("2026-12-03")).Consumption.Tenths);
        var end = await Read("2026-12-04");
        Assert.Equal("25000", end.PurchasedMilliliters);
        Assert.Equal("125000", end.RunningCents);
        Assert.Equal("35000", end.Consumption.Milliliters);
        Assert.Equal("70", end.Consumption.Tenths);
    }

    [Fact]
    public async Task MissingBeforeChangesConsumptionButNotPurchases()
    {
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        await using var garage = fixture.Garage();
        var cars = new GarageService(garage, clock);
        async Task<RefuelingView> Add(int day, long ml, long? km)
        {
            await using var db = fixture.Open();
            var fuel = new RefuelingService(db, cars, clock, fixture.Protection);
            var input = new RefuelingInput(Guid.NewGuid(), new(2026, 12, day), "Benzin", ml, ml * 5,
                Odometer: km, Tank: km == null ? "partial" : "full");
            var saved = await fuel.SaveAsync(owner, vehicle, new(input), default);
            Assert.True(saved.Created);
            return saved.Saved!;
        }

        async Task Mark(RefuelingView fill, bool missing, long version = 1)
        {
            await using var db = fixture.Open();
            var changes = new PaymentChangeService(db, cars, clock, fixture.Protection);
            var edit = new PaymentEdit(version, Refueling: fill.Input with { MissingBefore = missing });
            var result = await changes.EditAsync(owner, vehicle, fill.Id, new(Guid.NewGuid(), edit), default);
            Assert.True(result.Applied);
        }

        async Task Check(string? tenths, string used, string km, bool gap, bool firstOnly = false)
        {
            await using var db = fixture.Open();
            var reader = new TransactionHistoryReader(db, cars, clock);
            var selection = firstOnly
                ? new HistorySelection("range", From: "2026-12-02", To: "2026-12-16")
                : new HistorySelection();
            var snapshot = await reader.ReadReportAsync(owner, vehicle, selection, default);
            Assert.Equal(firstOnly ? 3 : 4, snapshot!.Items.Count);
            var report = VehicleReport.Create(vehicle, selection, snapshot);
            Assert.Equal(firstOnly ? "325000" : "375000", report.RunningCents);
            Assert.Equal(report.RunningCents, report.Categories["fuel"]);
            Assert.Equal(firstOnly ? "65000" : "75000", report.PurchasedMilliliters);
            Assert.Equal(tenths, report.Consumption.Tenths);
            Assert.Equal(used, report.Consumption.Milliliters);
            Assert.Equal(km, report.Consumption.Kilometers);
            if (gap) Assert.Equal("missing", Assert.Single(report.Consumption.Excluded));
            else Assert.Empty(report.Consumption.Excluded);
        }

        await Add(2, 30000, 48000);
        var partial = await Add(8, 10000, null);
        var shared = await Add(16, 25000, 48500);
        var last = await Add(20, 10000, 48600);
        await Check("75", "45000", "600", false);
        await Mark(last, true);
        await Check("70", "35000", "500", true);
        await Mark(last, false, 2);
        await Check("75", "45000", "600", false);
        await Mark(shared, true);
        await Check("100", "10000", "100", true);
        await Mark(shared, false, 2);
        await Mark(partial, true);
        await Check(null, "0", "0", true, firstOnly: true);
        await Mark(partial, false, 2);
        await Check("70", "35000", "500", false, firstOnly: true);
    }

    [Fact]
    public async Task ChangingOnlyMissingBeforeRequiresFreshDuplicateApproval()
    {
        var owner = Guid.NewGuid();
        var vehicle = await fixture.Vehicle(owner);
        await using var garage = fixture.Garage();
        var cars = new GarageService(garage, clock);
        await using var db = fixture.Open();
        var fuel = new RefuelingService(db, cars, clock, fixture.Protection);
        var original = new RefuelingInput(Guid.NewGuid(), new(2026, 12, 10), "Benzin",
            25000, 125000, "İzmir", Tank: "full", MissingBefore: false);
        var first = (await fuel.SaveAsync(owner, vehicle, new(original), default)).Saved!;
        var other = original with { DraftId = Guid.NewGuid() };
        var preview = (await fuel.PreviewAsync(owner, vehicle, other, default)).Preview!;
        Assert.Equal(first.Id, preview.Previous!.Id);
        Assert.NotNull(preview.ConfirmationToken);
        var marked = other with { MissingBefore = true };
        var rejected = await fuel.SaveAsync(owner, vehicle,
            new(marked, first.Id, preview.ConfirmationToken), default);
        Assert.Equal("duplicate_changed", rejected.Error);
        Assert.Null(rejected.Saved);
        Assert.Single(await db.Payments.Where(p => p.VehicleId == vehicle).ToListAsync());
        var fresh = rejected.Preview!.ConfirmationToken;
        Assert.NotNull(fresh);
        var accepted = await fuel.SaveAsync(owner, vehicle, new(marked, first.Id, fresh), default);
        Assert.True(accepted.Created);
        Assert.True(accepted.Saved!.Input.MissingBefore);

        var changes = new PaymentChangeService(db, cars, clock, fixture.Protection);
        var edit = new PaymentEdit(first.Version, Refueling: original);
        var check = await changes.PreviewAsync(owner, vehicle, first.Id, edit, default);
        var token = check.Preview!.ConfirmationToken;
        Assert.NotNull(token);
        var updated = edit with { Refueling = original with { MissingBefore = true } };
        var stale = await changes.EditAsync(owner, vehicle, first.Id,
            new(Guid.NewGuid(), updated, accepted.Saved.Id, token), default);
        Assert.Equal("duplicate_changed", stale.Error);
        Assert.False(stale.Applied);
        db.ChangeTracker.Clear();
        var unchanged = await db.Payments.Include(p => p.Refueling).SingleAsync(p => p.Id == first.Id);
        Assert.Equal(1, unchanged.Version);
        Assert.False(unchanged.Refueling!.MissingBefore);
    }

    [Fact]
    public async Task MissingBeforeFill()
    {
        await using var source = fixture.Open();
        var connection = new Npgsql.NpgsqlConnectionStringBuilder(source.Database.GetConnectionString())
            { Database = "report_upgrade" };
        await using var db = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(connection.ConnectionString).Options);
        await db.GetService<IMigrator>().MigrateAsync("20261230172941_PaymentChanges");
        var owner = fixture.ExistingOwner;
        var vehicle = fixture.ExistingVehicle;
        var day = new DateOnly(2026, 12, 10);
        var id = Guid.CreateVersion7();
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "TransactionDrafts" ("Id","AccountId","DraftId") VALUES ({id},{owner},{id})""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Payments" ("Id","TransactionDraftId","VehicleId","Date","Amount","Version") VALUES ({id},{id},{vehicle},{day},1250.50,1)""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Refuelings" ("PaymentId","FuelType","Liters","StationKey","Tank") VALUES ({id},'Benzin',25,'','full')""");
        await db.Database.MigrateAsync();
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, clock);
        var fuel = new RefuelingService(db, reader, clock, fixture.Protection);
        var changes = new PaymentChangeService(db, reader, clock, fixture.Protection);
        var old = new RefuelingInput(id, day, "Benzin", 25000, 125050, Tank: "full");
        Assert.Equal(old, (await fuel.SaveAsync(owner, vehicle, new(old), default)).Saved!.Input);
        var marked = old with { MissingBefore = true };
        Assert.Equal("draft_conflict", (await fuel.SaveAsync(owner, vehicle, new(marked), default)).Error);
        async Task Edit(long version, RefuelingInput input, bool expected)
        {
            var request = new EditConfirmation(Guid.NewGuid(), new(version, Refueling: input));
            Assert.True((await changes.EditAsync(owner, vehicle, id, request, default)).Applied);
            Assert.True((await changes.EditAsync(owner, vehicle, id, request, default)).Replayed);
            db.ChangeTracker.Clear();
            Assert.Equal(expected, (await db.Payments.Include(x => x.Refueling).SingleAsync()).Refueling!.MissingBefore);
        }
        await Edit(1, marked, true);
        await Edit(2, old with { AmountCents = 125000 }, true);
        await Edit(3, old with { MissingBefore = false }, false);
        var next = marked with { DraftId = Guid.NewGuid(), Date = day.AddDays(1) };
        var created = await fuel.SaveAsync(owner, vehicle, new(next), default);
        Assert.True(created.Created);
        Assert.True(created.Saved!.Input.MissingBefore);
        Assert.Equal(created.Saved, (await fuel.SaveAsync(owner, vehicle, new(next), default)).Saved);
    }
}
