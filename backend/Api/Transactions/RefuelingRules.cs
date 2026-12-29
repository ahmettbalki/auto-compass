using System.Globalization;

namespace AutoCompass.Transactions;

public static class RefuelingRules
{
    private static readonly TimeZoneInfo Istanbul = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");
    private static readonly CultureInfo Turkish = CultureInfo.GetCultureInfo("tr-TR");

    public static DateOnly Today(TimeProvider clock) =>
        DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), Istanbul).DateTime);

    public static RefuelingInput Clean(RefuelingInput input) => input with
    {
        FuelType = input.FuelType?.Trim(),
        Station = string.IsNullOrWhiteSpace(input.Station) ? null : input.Station.Trim(),
        Tank = input.Tank ?? "unknown"
    };

    public static string StationKey(string? station) =>
        string.Join(' ', (station ?? "").Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))
            .Normalize().ToUpper(Turkish);

    // The product can exceed Int64 even when both operands fit.
    public static string? CalculatedCents(RefuelingInput input) =>
        input.UnitPriceTenThousandths is long price
            ? decimal.Round((decimal)input.Milliliters * price / 100000m, 0, MidpointRounding.AwayFromZero)
                .ToString("0", CultureInfo.InvariantCulture)
            : null;

    public static string? Validate(RefuelingInput input, DateOnly purchase, DateOnly today)
    {
        if (input.DraftId == Guid.Empty) return "invalid_draft";
        if (input.Date == default || input.Date < purchase || input.Date > today) return "invalid_date";
        if (string.IsNullOrWhiteSpace(input.FuelType) || input.FuelType.Length > 40 ||
            input.FuelType.Any(char.IsControl)) return "invalid_fuel";
        if (input.Milliliters is <= 0 or > 999999999999) return "invalid_volume";
        if (input.AmountCents is <= 0 or > 999999999999999999) return "invalid_amount";
        if (input.UnitPriceTenThousandths is <= 0 or > 999999999999) return "invalid_price";
        if (input.Odometer < 0) return "invalid_odometer";
        if (input.Station is { } station && (station.Length > 120 || station.Any(char.IsControl)))
            return "invalid_station";
        if (input.Tank is not (null or "unknown" or "full" or "partial")) return "invalid_tank";
        return null;
    }

    public static bool Fits(long? value, long lower, long? upper) =>
        value is null || (value >= lower && (upper is null || value <= upper));
}
