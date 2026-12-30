using AutoCompass.Garage;
using AutoCompass.Transactions;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public class HistoryPersistenceTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task PaymentsStayScopedOrderedAndUnique()
    {
        var owner = Guid.NewGuid();
        var car = await fixture.Vehicle(owner);
        var other = await fixture.Vehicle(owner);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var clock = new GarageClock();
        var reader = new GarageService(garage, clock);
        var history = new TransactionHistoryReader(db, reader, clock);
        var expense = new ExpenseService(db, reader, clock, fixture.Protection);
        var fuel = new RefuelingService(db, reader, clock, fixture.Protection);
        async Task<HistorySnapshot> Read(string category = "all") =>
            (await history.ReadAsync(owner, car, new(Category: category), default))!;
        var day = new DateOnly(2026, 12, 10);
        ExpenseInput Input(string category) => new(Guid.CreateVersion7(), day, category, 1);
        Assert.False((await Read()).HasPayments);
        Assert.True((await expense.SaveAsync(owner, other, new(Input("tax")), default)).Created);
        Assert.True((await expense.SaveAsync(owner, car, new(Input("tax") with { Date = day.AddMonths(-1) }), default)).Created);
        Assert.NotNull((await expense.PreviewAsync(owner, car, Input("tax"), default)).Preview);
        Assert.True((await Read()).HasPayments);
        Assert.Empty((await Read()).Items);
        var parking = Input("parking");
        Assert.True((await expense.SaveAsync(owner, car, new(parking), default)).Created);
        Assert.True((await expense.SaveAsync(owner, car, new(Input("toll")), default)).Created);
        Assert.False((await expense.SaveAsync(owner, car, new(parking), default)).Created);
        var two = (await Read()).Items;
        Assert.Equal(new[] { "toll", "parking" }, two.Select(x => x.Category));
        Assert.Equal(2, two.Sum(x => x.AmountCents));
        Assert.Equal(two, (await Read()).Items);
        var fill = new RefuelingInput(Guid.CreateVersion7(), day, "Benzin", 25000, 125050);
        Assert.True((await fuel.SaveAsync(owner, car, new(fill), default)).Created);
        Assert.Equal("fuel", (await Read()).Items.First().Category);
        foreach (var category in new[] { "maintenance", "repair", "tires", "insurance", "tax", "inspection" })
            Assert.True((await expense.SaveAsync(owner, car, new(Input(category)), default)).Created);
        var rows = (await Read()).Items;
        Assert.Equal(9, rows.Count);
        foreach (var row in rows) Assert.Equal(row, Assert.Single((await Read(row.Category)).Items));
        Assert.Null(await history.ReadAsync(Guid.NewGuid(), car, new(), default));
    }
}
