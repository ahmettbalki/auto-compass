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

    private async Task<RefuelingResult> Save(Guid vehicle, RefuelingInput input, Guid? separate = null)
    {
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new RefuelingService(db, new GarageService(garage, new GarageClock()), new GarageClock());
        return await service.SaveAsync(owner, vehicle, new(input, separate), default);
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
        var second = await Save(vehicle, next, first.Id);
        Assert.True(second.Created);
        var stale = await Save(vehicle, next with { DraftId = Guid.CreateVersion7() }, first.Id);
        Assert.Equal(second.Saved, stale.Preview!.Previous);
        Assert.True((await Save(vehicle, Input())).Created);
        Assert.Equal("duplicate_changed", (await Save(vehicle, Input())).Error);
        await using var db = fixture.Open();
        Assert.Equal(3, await db.Payments.CountAsync(x => x.VehicleId == vehicle));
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
        var service = new RefuelingService(db, reader, new GarageClock());
        Assert.Equal(48700, (await service.ListAsync(owner, vehicle, default))!.CurrentOdometer);
        Assert.Equal(48000, (await reader.FindAsync(owner, vehicle, default))!.Odometer);
        var race = await Task.WhenAll(Add(21, 49000), Add(22, 48900));
        Assert.Single(race, x => x.Created);
        Assert.Single(race, x => x.Error == "invalid_odometer");
    }
}
