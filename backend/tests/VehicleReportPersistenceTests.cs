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
