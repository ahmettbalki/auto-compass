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

    [Fact]
    public async Task OnlyConfirmedPaymentPersistsWithOriginalValues()
    {
        var owner = Guid.CreateVersion7();
        var vehicle = await fixture.Vehicle(owner);
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, new GarageClock());
        var input = new RefuelingInput(Guid.CreateVersion7(), new(2026, 12, 16), "Benzin", 25000, 125000);
        await using (var db = fixture.Open())
        {
            var service = new RefuelingService(db, reader, new GarageClock(), fixture.Protection);
            Assert.Equal(48000, (await service.ListAsync(owner, vehicle, default))!.CurrentOdometer);
            Assert.NotNull((await service.PreviewAsync(owner, vehicle, input, default)).Preview);
            Assert.Equal("invalid_volume", (await service.SaveAsync(owner, vehicle,
                new(input with { Milliliters = 0 }), default)).Error);
            Assert.Empty(await db.Drafts.Where(x => x.AccountId == owner).ToListAsync());
            Assert.True((await service.SaveAsync(owner, vehicle, new(input), default)).Created);
            var payment = Assert.Single(await db.Payments.Include(x => x.Refueling)
                .Where(x => x.VehicleId == vehicle).ToListAsync());
            Assert.Equal(1250m, payment.Amount);
            Assert.NotNull(payment.Refueling);
            Assert.Equal(25m, payment.Refueling.Liters);
            Assert.Null(payment.Odometer);
            Assert.Equal("unknown", payment.Refueling.Tank);
            var older = input with { DraftId = Guid.CreateVersion7(), Date = input.Date.AddDays(-1),
                Milliliters = 1000, UnitPriceTenThousandths = 500050, AmountCents = 5000,
                Tank = "partial", Station = "İnci  Petrol", Odometer = 48200 };
            Assert.Equal("5001", (await service.PreviewAsync(owner, vehicle, older, default)).Preview!.CalculatedCents);
            Assert.True((await service.SaveAsync(owner, vehicle, new(older), default)).Created);
            var sameDay = input with { DraftId = Guid.CreateVersion7(), Tank = "full", AmountCents = 1 };
            Assert.True((await service.SaveAsync(owner, vehicle, new(sameDay), default)).Created);
        }
        await using var reopened = fixture.Open();
        var read = new RefuelingService(reopened, reader, new GarageClock(), fixture.Protection);
        var list = (await read.ListAsync(owner, vehicle, default))!;
        Assert.Equal(3, list.Items.Count);
        Assert.Equal("full", list.Items[0].Input.Tank);
        Assert.Equal(input.DraftId, list.Items[1].Input.DraftId);
        var detail = (await read.FindAsync(owner, vehicle, list.Items[2].Id, default))!.Input;
        Assert.Equal("partial", detail.Tank);
        Assert.Equal("İnci  Petrol", detail.Station);
        Assert.Equal(48200, detail.Odometer);
        Assert.Equal(500050, detail.UnitPriceTenThousandths);
        Assert.Equal(5000, detail.AmountCents);
    }

    [Fact]
    public async Task FailedRefuelingInsertRollsBackDraftAndPayment()
    {
        var owner = Guid.CreateVersion7();
        var vehicle = await fixture.Vehicle(owner);
        await using var garage = fixture.Garage();
        await using var db = fixture.Open();
        var before = await db.Refuelings.CountAsync();
        await db.Database.ExecuteSqlRawAsync("""
            ALTER TABLE "Refuelings" ADD CONSTRAINT fail_insert CHECK ("FuelType" <> 'FailTest')
            """);
        try
        {
            var service = new RefuelingService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);
            var bad = new RefuelingInput(Guid.CreateVersion7(), new(2026, 12, 16), "FailTest", 1, 1);
            var error = await Assert.ThrowsAsync<DbUpdateException>(() =>
                service.SaveAsync(owner, vehicle, new(bad), default));
            Assert.Equal("fail_insert", Assert.IsType<Npgsql.PostgresException>(error.InnerException).ConstraintName);
            await using var check = fixture.Open();
            Assert.False(await check.Drafts.AnyAsync(x => x.AccountId == owner));
            Assert.False(await check.Payments.AnyAsync(x => x.VehicleId == vehicle));
            Assert.Equal(before, await check.Refuelings.CountAsync());
        }
        finally
        {
            await db.Database.ExecuteSqlRawAsync("""ALTER TABLE "Refuelings" DROP CONSTRAINT fail_insert""");
        }
    }
}
