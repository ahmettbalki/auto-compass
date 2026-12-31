using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;
using AutoCompass.Garage;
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
