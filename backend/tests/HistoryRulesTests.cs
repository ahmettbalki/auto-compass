using AutoCompass.Transactions;
using Xunit;

public class HistoryRulesTests
{
    private static readonly DateOnly Purchase = new(2026, 11, 15), Today = new(2026, 12, 30);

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
