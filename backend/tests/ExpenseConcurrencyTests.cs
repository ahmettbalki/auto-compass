using AutoCompass.Garage;
using AutoCompass.Transactions;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class ExpenseConcurrencyTests(RefuelingFixture fixture)
{
    private readonly Guid owner = Guid.CreateVersion7();
    private static ExpenseInput Input(int day = 10, long? km = null) =>
        new(Guid.CreateVersion7(), new(2026, 12, day), "maintenance", 240000, "Servis", km, "Yağ");

    private async Task<ExpenseResult> Save(Guid vehicle, ExpenseInput input, ExpensePreview? review = null)
    {
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new ExpenseService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);
        return await service.SaveAsync(owner, vehicle, new(input, review?.Previous?.Id, review?.ConfirmationToken), default);
    }

    private async Task<RefuelingResult> Fuel(Guid vehicle, int day, long km, Guid? draft = null)
    {
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new RefuelingService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);
        var input = new RefuelingInput(draft ?? Guid.CreateVersion7(), new(2026, 12, day), "Benzin", 1000, 5000, null, km);
        return await service.SaveAsync(owner, vehicle, new(input), default);
    }

    [Fact]
    public async Task OneDraftAcrossConcurrentRetriesAndPaymentTypes()
    {
        var car = await fixture.Vehicle(owner);
        var input = Input();
        var results = await Task.WhenAll(Save(car, input), Save(car, input));
        Assert.Single(results, r => r.Created);
        Assert.Equal(results[0].Saved!.Id, results[1].Saved!.Id);
        Assert.Equal(results[0].Saved, (await Save(car, input)).Saved);
        Assert.Equal("draft_conflict", (await Save(car, input with { Description = "Başka" })).Error);
        Assert.Equal("draft_conflict", (await Fuel(car, 10, 48000, input.DraftId)).Error);
        var other = Input(11);
        Assert.True((await Fuel(car, 11, 48000, other.DraftId)).Created);
        Assert.Equal("draft_conflict", (await Save(car, other)).Error);
    }

    [Fact]
    public async Task OnlyLatestReviewedMatchCanBeConfirmed()
    {
        var car = await fixture.Vehicle(owner);
        var inputs = new[] { Input(), Input() with { Business = "İkinci", Description = "Farklı" } };
        var results = await Task.WhenAll(inputs.Select(x => Save(car, x)));
        var first = Assert.Single(results, x => x.Created).Saved!;
        var pending = Assert.Single(results, x => x.Error == "duplicate_changed").Preview!;
        Assert.Equal(first, pending.Previous);
        var next = inputs.Single(x => x.DraftId != first.Input.DraftId);
        Assert.Equal("duplicate_changed", (await Save(car, next with { Description = "Yeni" }, pending)).Error);
        Assert.Equal("duplicate_changed", (await Save(car, next, pending with { ConfirmationToken = "bad" })).Error);
        Assert.Equal("invalid_request", (await Save(car, next, pending with { ConfirmationToken = new string('x', 2049) })).Error);
        var third = Input();
        var stale = (await Save(car, third)).Preview!;
        var second = (await Save(car, next, pending)).Saved!;
        Assert.Equal(next, second.Input);
        var refreshed = await Save(car, third, stale);
        Assert.Equal("duplicate_changed", refreshed.Error);
        Assert.Equal(second, refreshed.Preview!.Previous);
        Assert.True((await Save(car, Input(11))).Created);
        Assert.True((await Save(car, Input() with { Category = "repair" })).Created);
        Assert.True((await Save(car, Input() with { AmountCents = 1 })).Created);
        Assert.True((await Save(await fixture.Vehicle(owner), Input())).Created);
    }

    [Fact]
    public async Task BothKindsShareInclusiveBoundsAndCurrentReading()
    {
        var car = await fixture.Vehicle(owner);
        Assert.True((await Fuel(car, 9, 48200)).Created);
        Assert.True((await Save(car, Input(11, 48500))).Created);
        foreach (var km in new[] { 48199, 48501 })
            Assert.Equal("invalid_odometer", (await Save(car, Input(10, km))).Error);
        Assert.Equal("invalid_odometer", (await Fuel(car, 10, 48501)).Error);
        Assert.True((await Save(car, Input(10, 48200))).Created);
        Assert.True((await Save(car, Input(10, 48500) with { AmountCents = 2 })).Created);
        Assert.True((await Save(car, Input(12, 48700))).Created);
        Assert.True((await Fuel(car, 12, 48600)).Created);
        Assert.True((await Save(car, Input(13))).Created);
        Assert.True((await Save(car, Input(8, 48001))).Created);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, new GarageClock());
        var expense = new ExpenseService(db, reader, new GarageClock(), fixture.Protection);
        var fuel = new RefuelingService(db, reader, new GarageClock(), fixture.Protection);
        Assert.Equal(48700, (await expense.ListAsync(owner, car, default))!.CurrentOdometer);
        Assert.Equal(48700, (await fuel.ListAsync(owner, car, default))!.CurrentOdometer);
        Assert.Equal(48000, (await reader.FindAsync(owner, car, default))!.Odometer);
        var a = Save(car, Input(14, 49000));
        var b = Fuel(car, 15, 48900);
        await Task.WhenAll(a, b);
        Assert.NotEqual((await a).Created, (await b).Created);
        Assert.Equal("invalid_odometer", (await a).Error ?? (await b).Error);
    }
}
