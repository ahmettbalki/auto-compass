using AutoCompass.Reports;
using AutoCompass.Transactions;
using Xunit;

public sealed class VehicleReportRulesTests
{
    private static readonly DateOnly Day = new(2026, 12, 4);
    private static HistoryItem Fill(long? km, long ml, string tank = "full", bool missing = false,
        string fuel = "Benzin") => new(Guid.NewGuid(), Day, "fuel", 100)
        { Odometer = km, Milliliters = ml, Tank = tank, MissingBefore = missing, FuelType = fuel };
    private static FuelConsumption Read(params HistoryItem[] fills) => FuelConsumption.Calculate(fills, Day, Day);

    [Fact]
    public void PartialWithoutOdometer()
    {
        var first = Fill(48000, 30000);
        var middle = Fill(null, 10000, "partial");
        Assert.Null(Read(first).Tenths);
        Assert.Null(Read(first, middle).Tenths);
        var last = Fill(48500, 25000, fuel: "BENZİN");
        var result = Read(first, middle, last);
        Assert.Equal("35000", result.Milliliters);
        Assert.Equal("500", result.Kilometers);
        Assert.Equal("70", result.Tenths);
        Assert.Empty(result.Excluded);
        var gap = Read(first, middle with { MissingBefore = true }, last);
        Assert.Null(gap.Tenths);
        Assert.Contains("missing", gap.Excluded);
    }

    [Fact]
    public void WeightByDistanceAndRoundOnce()
    {
        var a = Fill(48000, 30000);
        var b = Fill(48500, 35000);
        var c = Fill(48600, 10000);
        Assert.Equal("75", Read(a, b, c).Tenths);
        Assert.Equal("70", Read(a, b, c with { MissingBefore = true }).Tenths);
        Assert.Equal("100", Read(a, b with { MissingBefore = true }, c).Tenths);
        Assert.Equal("63", Read(a, Fill(48400, 25000)).Tenths);
        Assert.Equal("62", Read(a, Fill(48400, 24999)).Tenths);
        Assert.Equal("62", Read(a, Fill(48400, 25000), Fill(48800, 24999)).Tenths);
        Assert.Equal("999999999999", Read(a, Fill(48001, 999999999999)).Tenths);
    }

    [Fact]
    public void InvalidIntervalsRestart()
    {
        var a = Fill(48000, 30000);
        var b = Fill(48500, 35000);
        var c = Fill(48600, 10000);
        foreach (var (row, reason) in new[]
        {
            (Fill(null, 10000, "unknown"), "tank"),
            (Fill(null, 10000), "odometer"),
            (Fill(48200, 10000, "partial", fuel: "LPG"), "fuel"),
            (Fill(48200, 10000, "partial", true), "missing")
        })
        {
            var invalid = Read(a, row, b);
            Assert.Null(invalid.Tenths);
            Assert.Contains(reason, invalid.Excluded);
            Assert.Equal("100", Read(a, row, b, c).Tenths);
        }
        var equal = Read(a, Fill(48000, 25000));
        Assert.Null(equal.Tenths);
        Assert.Contains("distance", equal.Excluded);
        Assert.Equal("70", Read(a, Fill(48000, 25000), b).Tenths);
        Assert.Null(Read(a, b with { FuelType = "LPG" }).Tenths);
    }
}
