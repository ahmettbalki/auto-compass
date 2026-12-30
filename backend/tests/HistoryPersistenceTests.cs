using AutoCompass.Garage;
using AutoCompass.Transactions;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public class HistoryPersistenceTests(RefuelingFixture fixture)
{
    private sealed class HistoryClock(DateTimeOffset instant) : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => instant;
    }

    [Fact]
    public async Task RangeIncludesBothEndsAndSingleDayAcrossIstanbulMonthChange()
    {
        var owner = Guid.NewGuid();
        var car = await fixture.Vehicle(owner);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var clock = new GarageClock();
        var reader = new GarageService(garage, clock);
        var expense = new ExpenseService(db, reader, clock, fixture.Protection);
        async Task<Guid> Pay(DateOnly date, long amount)
        {
            var input = new ExpenseInput(Guid.CreateVersion7(), date, "parking", amount);
            var result = await expense.SaveAsync(owner, car, new(input), default);
            Assert.True(result.Created);
            return result.Saved!.Id;
        }

        var first = new DateOnly(2026, 11, 30);
        var last = new DateOnly(2026, 12, 1);
        var earlier = await Pay(first.AddDays(-1), 1000);
        var start = await Pay(first, 125050);
        var end = await Pay(last, 240000);
        await Pay(last.AddDays(1), 2000);

        async Task<AutoCompass.Reports.HistoryReport> Read(HistorySelection selection, TimeProvider time)
        {
            var history = new TransactionHistoryReader(db, reader, time);
            var snapshot = await history.ReadAsync(owner, car, selection, default);
            Assert.NotNull(snapshot);
            return AutoCompass.Reports.HistoryReport.Create(car, selection, snapshot);
        }

        var range = new HistorySelection("range", From: "2026-11-30", To: "2026-12-01");
        var both = await Read(range, clock);
        Assert.Equal(new[] { end, start }, both.Items.Select(item => item.Id));
        Assert.Equal("365050", both.RunningCents);
        var single = await Read(range with { To = range.From }, clock);
        Assert.Equal(start, Assert.Single(single.Items).Id);
        Assert.Equal("125050", single.RunningCents);

        var midnight = new DateTimeOffset(2026, 11, 30, 21, 0, 0, TimeSpan.Zero);
        var november = await Read(new(), new HistoryClock(midnight.AddSeconds(-1)));
        Assert.Equal(first, november.Today);
        Assert.Equal("2026-11", november.Selection.Month);
        Assert.Equal(new[] { start, earlier }, november.Items.Select(item => item.Id));
        Assert.Equal("126050", november.RunningCents);
        var december = await Read(new(), new HistoryClock(midnight));
        Assert.Equal(last, december.Today);
        Assert.Equal("2026-12", december.Selection.Month);
        Assert.Equal(end, Assert.Single(december.Items).Id);
        Assert.Equal("240000", december.RunningCents);
    }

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
