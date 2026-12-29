using AutoCompass.Transactions;
using Xunit;

public sealed class ExpenseRulesTests
{
    private static readonly DateOnly Day = new(2026, 12, 10);
    private static readonly ExpenseInput Valid = new(Guid.CreateVersion7(), Day, "tax", 1);
    private static string? Error(ExpenseInput input) => ExpenseRules.Validate(input, Day, Day);

    [Fact]
    public void OnlyEightExpenseCategoriesAndExactAmountsAreAccepted()
    {
        foreach (var category in new[] { "maintenance", "repair", "tires", "insurance", "tax", "inspection", "parking", "toll" })
            Assert.Null(Error(Valid with { Category = category }));
        foreach (var category in new[] { null, "", "fuel", "other" })
            Assert.Equal("invalid_category", Error(Valid with { Category = category }));
        Assert.Null(Error(Valid with { AmountCents = 999999999999999999, Odometer = 0 }));
        foreach (var amount in new[] { -1L, 0, 1000000000000000000 })
            Assert.Equal("invalid_amount", Error(Valid with { AmountCents = amount }));
        Assert.Equal("invalid_odometer", Error(Valid with { Odometer = -1 }));
        Assert.Equal("invalid_draft", Error(Valid with { DraftId = Guid.Empty }));
        foreach (var date in new[] { default, Day.AddDays(-1), Day.AddDays(1) })
            Assert.Equal("invalid_date", Error(Valid with { Date = date }));
    }

    [Fact]
    public void CountsVisibleCharactersWithoutTruncating()
    {
        var business = string.Concat(Enumerable.Repeat("s\u0327", 120));
        var description = string.Concat(Enumerable.Repeat("🚙", 500));
        Assert.Null(Error(Valid with { Business = business, Description = description }));
        Assert.Equal("invalid_business", Error(Valid with { Business = business + "a" }));
        Assert.Equal("invalid_description", Error(Valid with { Description = description + "a" }));
        Assert.Equal(Valid, ExpenseRules.Clean(Valid with { Business = " ", Description = "  " }));
    }
}
