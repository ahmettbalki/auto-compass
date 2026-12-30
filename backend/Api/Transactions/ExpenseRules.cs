using System.Globalization;

namespace AutoCompass.Transactions;

public static class ExpenseRules
{
    public static ExpenseInput Clean(ExpenseInput input) => input with
    {
        Business = string.IsNullOrWhiteSpace(input.Business) ? null : input.Business.Trim(),
        Description = string.IsNullOrWhiteSpace(input.Description) ? null : input.Description.Trim()
    };

    private static bool Invalid(string? text, int limit) => text is not null &&
        (text.Any(char.IsControl) || new StringInfo(text).LengthInTextElements > limit);

    public static string? Validate(ExpenseInput input, DateOnly purchase, DateOnly today)
    {
        if (input.DraftId == Guid.Empty) return "invalid_draft";
        if (input.Date == default || input.Date < purchase || input.Date > today) return "invalid_date";
        if (input.Category is not ("maintenance" or "repair" or "tires" or "insurance" or
            "tax" or "inspection" or "parking" or "toll")) return "invalid_category";
        if (input.AmountCents is <= 0 or > 999999999999999999) return "invalid_amount";
        if (input.Odometer < 0) return "invalid_odometer";
        if (Invalid(input.Business, 120)) return "invalid_business";
        if (Invalid(input.Description, 500)) return "invalid_description";
        return null;
    }
}
