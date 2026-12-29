using AutoCompass.Transactions;
using Xunit;

public sealed class RefuelingRulesTests
{
    private static readonly DateOnly Day = new(2026, 12, 16);
    private static readonly RefuelingInput Valid = new(Guid.NewGuid(), Day, "Benzin", 1, 1);
    private sealed class Clock(int hour) : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => new(2026, 12, 16, hour, 0, 0, TimeSpan.Zero);
    }

    [Fact]
    public void IstanbulMidnightAndInclusiveDates()
    {
        Assert.Equal(Day, RefuelingRules.Today(new Clock(20)));
        Assert.Equal(Day.AddDays(1), RefuelingRules.Today(new Clock(21)));
        Assert.Null(RefuelingRules.Validate(Valid, Day, Day));
        Assert.Equal("invalid_date", RefuelingRules.Validate(Valid, Day.AddDays(1), Day.AddDays(2)));
        Assert.Equal("invalid_date", RefuelingRules.Validate(Valid, Day.AddDays(-2), Day.AddDays(-1)));
    }

    [Fact]
    public void RejectsInvalidFieldsBeforePersistence()
    {
        static string? Error(RefuelingInput input) => RefuelingRules.Validate(input, Day, Day);
        Assert.Equal("invalid_draft", Error(Valid with { DraftId = Guid.Empty }));
        Assert.Equal("invalid_date", Error(Valid with { Date = default }));
        foreach (var fuel in new[] { null, "  ", new string('x', 41) })
            Assert.Equal("invalid_fuel", Error(Valid with { FuelType = fuel }));
        foreach (long n in new[] { 0L, -1, 1000000000000000000 })
        {
            Assert.Equal("invalid_volume", Error(Valid with { Milliliters = n }));
            Assert.Equal("invalid_amount", Error(Valid with { AmountCents = n }));
            Assert.Equal("invalid_price", Error(Valid with { UnitPriceTenThousandths = n }));
        }
        Assert.Equal("invalid_station", Error(Valid with { Station = new string('s', 121) }));
        Assert.Equal("invalid_tank", Error(Valid with { Tank = "empty" }));
        Assert.Equal("invalid_odometer", Error(Valid with { Odometer = -1 }));
        Assert.Null(Error(Valid with { Milliliters = 999999999999, AmountCents = 999999999999999999,
            UnitPriceTenThousandths = 999999999999 }));
    }

    [Fact]
    public void ExactAmountsAndTurkishStation()
    {
        Assert.Equal("5001", RefuelingRules.CalculatedCents(Valid with
            { Milliliters = 1000, UnitPriceTenThousandths = 500050 }));
        Assert.Equal("9999999999980000000", RefuelingRules.CalculatedCents(Valid with
            { Milliliters = 999999999999, UnitPriceTenThousandths = 999999999999 }));
        Assert.Equal(RefuelingRules.StationKey(" İNCİ  PETROL "), RefuelingRules.StationKey("inci petrol"));
        Assert.Equal(RefuelingRules.StationKey(null), RefuelingRules.StationKey(" "));
        Assert.NotEqual(RefuelingRules.StationKey(null), RefuelingRules.StationKey("i"));
    }

    [Theory]
    [InlineData(null, true)]
    [InlineData(48199L, false)]
    [InlineData(48200L, true)]
    [InlineData(48500L, true)]
    [InlineData(48501L, false)]
    public void InclusiveNeighbors(long? value, bool fits) =>
        Assert.Equal(fits, RefuelingRules.Fits(value, 48200, 48500));
}
