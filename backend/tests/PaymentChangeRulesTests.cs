using AutoCompass.Transactions;
using System.Text.Json;
using Xunit;

public sealed class PaymentChangeRulesTests
{
    private static readonly DateOnly Purchase = new(2026, 11, 15);
    private static readonly DateOnly Today = new(2026, 12, 30);

    [Fact]
    public void DateAndPrecisionBounds()
    {
        var fuel = new RefuelingInput(Guid.NewGuid(), Today, "Benzin", 1, 1, UnitPriceTenThousandths: 1);
        var expense = new ExpenseInput(Guid.NewGuid(), Today, "repair", 1);
        foreach (var day in new[] { Purchase.AddDays(-1), Purchase, Today, Today.AddDays(1) })
        {
            var expected = day < Purchase || day > Today ? "invalid_date" : null;
            Assert.Equal(expected, RefuelingRules.Validate(fuel with { Date = day }, Purchase, Today));
            Assert.Equal(expected, ExpenseRules.Validate(expense with { Date = day }, Purchase, Today));
        }
        foreach (var cents in new[] { 0L, 1000000000000000000L })
        {
            Assert.Equal("invalid_amount", ExpenseRules.Validate(expense with { AmountCents = cents }, Purchase, Today));
            Assert.Equal("invalid_amount", RefuelingRules.Validate(fuel with { AmountCents = cents }, Purchase, Today));
        }
        Assert.Equal("invalid_volume", RefuelingRules.Validate(fuel with { Milliliters = 0 }, Purchase, Today));
        Assert.Equal("invalid_price", RefuelingRules.Validate(fuel with { UnitPriceTenThousandths = 0 }, Purchase, Today));
        Assert.Equal("invalid_category", ExpenseRules.Validate(expense with { Category = "fuel" }, Purchase, Today));
        const string fractionalCent = """{"amountCents":100.1}""";
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<ExpenseInput>(fractionalCent, JsonSerializerOptions.Web));
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<RefuelingInput>(fractionalCent, JsonSerializerOptions.Web));
    }

    [Fact]
    public void PaidAmountWins()
    {
        var input = RefuelingRules.Clean(new(Guid.NewGuid(), Today, "Benzin", 1000, 4200,
            Station: "  ", UnitPriceTenThousandths: 430050));
        Assert.Null(RefuelingRules.Validate(input, Purchase, Today));
        Assert.Equal("4301", RefuelingRules.CalculatedCents(input));
        Assert.Equal(4200, input.AmountCents);
        Assert.Null(input.Station);
    }
}
