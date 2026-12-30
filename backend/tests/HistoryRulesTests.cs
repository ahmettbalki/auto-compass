using AutoCompass.Transactions;
using Xunit;

public class HistoryRulesTests
{
    private static readonly DateOnly Purchase = new(2026, 11, 15), Today = new(2026, 12, 30);

    [Fact]
    public void TotalsKeepEveryCentAndOnlyIncludePurchaseForLifetime()
    {
        var car = Guid.NewGuid();
        var maintenance = new HistoryItem(Guid.NewGuid(), Today, "maintenance", 240000);
        var fuel = new HistoryItem(Guid.NewGuid(), Today, "fuel", 125050);
        var snapshot = new HistorySnapshot(Purchase, Today, 850000m, true, [fuel, maintenance]);
        AutoCompass.Reports.HistoryReport Report(HistorySelection choice, HistorySnapshot data) =>
            AutoCompass.Reports.HistoryReport.Create(car, choice, data);
        var month = Report(new(), snapshot);
        Assert.Equal("365050", month.RunningCents);
        Assert.Null(month.TotalCents);
        Assert.Null(month.PurchaseCents);
        Assert.Equal("85365050", Report(new("lifetime"), snapshot).TotalCents);
        var selected = Report(new("lifetime", "maintenance"), snapshot with { Items = [maintenance] });
        Assert.Equal("85000000", selected.PurchaseCents);
        Assert.Equal("85240000", selected.TotalCents);
        var large = Enumerable.Range(0, 10).Select(_ => fuel with { Id = Guid.NewGuid(), AmountCents = 999999999999999999 })
            .Append(maintenance with { AmountCents = 1 }).ToArray();
        Assert.Equal("9999999999999999991", Report(new(), snapshot with { Items = large }).RunningCents);
    }

    [Fact]
    public void InclusiveDatesAndMonthEdges()
    {
        Assert.Equal((new DateOnly(2026, 12, 1), Today), new HistorySelection().Bounds(Purchase, Today));
        Assert.Equal((Purchase, new DateOnly(2026, 11, 30)), new HistorySelection(Month: "2026-11").Bounds(Purchase, Today));
        Assert.Equal((Purchase, Today), new HistorySelection("lifetime").Bounds(Purchase, Today));
        var range = new HistorySelection("range", From: "2026-11-15", To: "2026-12-30");
        Assert.Equal((Purchase, Today), range.Bounds(Purchase, Today));
        Assert.Equal((Purchase, Purchase), (range with { To = range.From }).Bounds(Purchase, Today));
        foreach (var bad in new[] { range with { From = null }, range with { From = "2026-11-14" },
            range with { To = "2026-12-31" }, range with { To = "2026-11-31" },
            range with { From = "2026-12-30", To = "2026-12-29" }, new HistorySelection(Category: "other"),
            new HistorySelection(Month: "2026-10"), new HistorySelection(Month: "2027-01") })
            Assert.Null(bad.Bounds(Purchase, Today));
    }
}
