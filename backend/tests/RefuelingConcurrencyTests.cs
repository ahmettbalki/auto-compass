using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class RefuelingConcurrencyTests(RefuelingFixture fixture)
{
    private readonly Guid owner = Guid.CreateVersion7();
    private static RefuelingInput Input() => new(Guid.CreateVersion7(), new(2026, 12, 16), "Benzin", 25000, 125000);

    private async Task<RefuelingResult> Save(Guid vehicle, RefuelingInput input, Guid? separate = null,
        string? token = null)
    {
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new RefuelingService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);
        return await service.SaveAsync(owner, vehicle, new(input, separate, token), default);
    }

    [Fact]
    public async Task RetriesAndConcurrentDevicesResolveOnePayment()
    {
        var vehicle = await fixture.Vehicle(owner);
        var input = Input();
        var results = await Task.WhenAll(Save(vehicle, input), Save(vehicle, input));
        Assert.Single(results, x => x.Created);
        var id = results[0].Saved!.Id;
        Assert.Equal(id, results[1].Saved!.Id);
        Assert.Equal(id, (await Save(vehicle, input)).Saved!.Id);
        Assert.Equal("draft_conflict", (await Save(vehicle, input with { AmountCents = 1 })).Error);
        var other = await fixture.Vehicle(owner);
        Assert.Equal("draft_conflict", (await Save(other, input)).Error);
        Assert.True((await Save(other, Input())).Created);
        await using var db = fixture.Open();
        Assert.Single(await db.Payments.Where(x => x.VehicleId == vehicle).ToListAsync());
    }

    [Fact]
    public async Task DuplicateNeedsLatestExplicitConfirmation()
    {
        var vehicle = await fixture.Vehicle(owner);
        var a = Input() with { Station = "İNCİ  PETROL" };
        var b = Input() with { Station = "inci petrol" };
        var pair = await Task.WhenAll(Save(vehicle, a), Save(vehicle, b));
        var first = Assert.Single(pair, x => x.Created).Saved!;
        var warning = Assert.Single(pair, x => !x.Created);
        Assert.Equal(first, warning.Preview!.Previous);
        var next = first.Input.DraftId == a.DraftId ? b : a;
        var token = warning.Preview.ConfirmationToken;
        Assert.NotNull(token);
        var second = await Save(vehicle, next, first.Id, token);
        Assert.True(second.Created);
        var stale = await Save(vehicle, next with { DraftId = Guid.CreateVersion7() }, first.Id, token);
        Assert.Equal(second.Saved, stale.Preview!.Previous);
        Assert.True((await Save(vehicle, Input())).Created);
        Assert.Equal("duplicate_changed", (await Save(vehicle, Input())).Error);
        await using var db = fixture.Open();
        Assert.Equal(3, await db.Payments.CountAsync(x => x.VehicleId == vehicle));
    }

    [Fact]
    public async Task SeparateConfirmationBindsEveryInputAndOnlyReplaysTheSavedDraft()
    {
        var vehicle = await fixture.Vehicle(owner);
        var first = (await Save(vehicle, Input())).Saved!;
        var next = Input();
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new RefuelingService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);
        var preview = (await service.PreviewAsync(owner, vehicle, next, default)).Preview!;
        Assert.Equal(first.Id, preview.Previous!.Id);
        var token = Assert.IsType<string>(preview.ConfirmationToken);
        foreach (var changed in new[] {
            next with { DraftId = Guid.CreateVersion7() }, next with { FuelType = "Motorin" },
            next with { Odometer = 48200 }, next with { Tank = "partial" },
            next with { UnitPriceTenThousandths = 500050 }, next with { Station = "Başka" }
        })
        {
            var rejected = await Save(vehicle, changed, first.Id, token);
            Assert.Equal("duplicate_changed", rejected.Error);
            Assert.NotNull(rejected.Preview);
            Assert.Null(rejected.Saved);
        }
        Assert.Equal("duplicate_changed", (await Save(vehicle, next, first.Id)).Error);
        Assert.Equal("duplicate_changed", (await Save(vehicle, next, first.Id, "invalid")).Error);
        Assert.Equal(1, await db.Payments.CountAsync(x => x.VehicleId == vehicle));
        var saved = await Save(vehicle, next, first.Id, token);
        Assert.True(saved.Created);
        Assert.Equal(saved.Saved, (await Save(vehicle, next, first.Id, token)).Saved);
        Assert.Equal(2, await db.Payments.CountAsync(x => x.VehicleId == vehicle));
    }

    [Fact]
    public async Task ConfirmationLengthIsCheckedBeforeStartingTheWriteTransaction()
    {
        var vehicle = await fixture.Vehicle(owner);
        var input = Input() with
        {
            FuelType = new string('Ş', 40), Station = new string('İ', 120),
            Milliliters = 999999999999, AmountCents = 999999999999999999,
            UnitPriceTenThousandths = 999999999999, Odometer = long.MaxValue, Tank = "unknown"
        };
        var previous = (await Save(vehicle, input)).Saved!;
        var next = input with { DraftId = Guid.CreateVersion7() };
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new RefuelingService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);

        // A second BeginTransaction on this context would throw before the rejection.
        await using (var guard = await db.Database.BeginTransactionAsync())
        {
            var oversized = new RefuelingConfirmation(next, previous.Id, new string('A', 2049));
            var rejected = await service.SaveAsync(owner, vehicle, oversized, default);
            Assert.Equal("invalid_request", rejected.Error);
            Assert.Null(rejected.Preview);
            Assert.Null(rejected.Saved);
        }

        var atLimit = await Save(vehicle, next, previous.Id, new string('A', 2048));
        Assert.Equal("duplicate_changed", atLimit.Error);
        Assert.Equal(1, await db.Payments.CountAsync(x => x.VehicleId == vehicle));
        var token = Assert.IsType<string>(atLimit.Preview!.ConfirmationToken);
        Assert.InRange(token.Length, 1, 2048);
        Assert.True((await Save(vehicle, next, previous.Id, token)).Created);
        Assert.Equal(2, await db.Payments.CountAsync(x => x.VehicleId == vehicle));
    }

    [Fact]
    public async Task NeighborBoundsIgnoreSameDayAndMissingReadings()
    {
        var vehicle = await fixture.Vehicle(owner);
        async Task<RefuelingResult> Add(int day, long? km) =>
            await Save(vehicle, Input() with { Date = new(2026, 12, day), Odometer = km,
                Station = Guid.NewGuid().ToString() });
        Assert.True((await Add(14, 48200)).Created);
        Assert.True((await Add(15, null)).Created);
        Assert.True((await Add(18, 48500)).Created);
        Assert.True((await Add(18, 48550)).Created);
        foreach (var km in new[] { 48199, 48501 })
            Assert.Equal("invalid_odometer", (await Add(16, km)).Error);
        foreach (var km in new[] { 48500, 48200 }) Assert.True((await Add(16, km)).Created);
        foreach (var km in new[] { 48700, 48600, 48700 }) Assert.True((await Add(19, km)).Created);
        Assert.True((await Add(20, null)).Created);
        Assert.True((await Add(13, 48000)).Created);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, new GarageClock());
        var service = new RefuelingService(db, reader, new GarageClock(), fixture.Protection);
        Assert.Equal(48700, (await service.ListAsync(owner, vehicle, default))!.CurrentOdometer);
        Assert.Equal(48000, (await reader.FindAsync(owner, vehicle, default))!.Odometer);
        var race = await Task.WhenAll(Add(21, 49000), Add(22, 48900));
        Assert.Single(race, x => x.Created);
        Assert.Single(race, x => x.Error == "invalid_odometer");
    }
}
