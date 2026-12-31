using System.Globalization;

namespace AutoCompass.Transactions;

public record HistorySelection(string Period = "month", string Category = "all",
    string? Month = null, string? From = null, string? To = null)
{
    private static bool Day(string? value, out DateOnly date) =>
        DateOnly.TryParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out date);

    public (DateOnly Start, DateOnly End)? Bounds(DateOnly purchase, DateOnly today)
    {
        if (Category is not ("all" or "fuel" or "maintenance" or "repair" or "tires" or "insurance"
            or "tax" or "inspection" or "parking" or "toll")) return null;
        if (Period == "range" && Month is null && Day(From, out var start) && Day(To, out var end)
            && purchase <= start && start <= end && end <= today) return (start, end);
        if (From != null || To != null) return null;
        if (Period == "lifetime" && Month is null) return (purchase, today);
        if (Period != "month") return null;
        var first = new DateOnly(today.Year, today.Month, 1);
        if (Month != null && !Day(Month + "-01", out first)) return null;
        var last = new DateOnly(first.Year, first.Month, DateTime.DaysInMonth(first.Year, first.Month));
        if (first > today || last < purchase) return null;
        return (first < purchase ? purchase : first, last > today ? today : last);
    }
}

public record HistoryItem(Guid Id, DateOnly Date, string Category, long AmountCents)
{
    // Available only to report readers. History's wire format stays unchanged.
    [System.Text.Json.Serialization.JsonIgnore] public long Milliliters { get; init; }
    [System.Text.Json.Serialization.JsonIgnore] public long? Odometer { get; init; }
    [System.Text.Json.Serialization.JsonIgnore] public string? Tank { get; init; }
    [System.Text.Json.Serialization.JsonIgnore] public string? FuelType { get; init; }
    [System.Text.Json.Serialization.JsonIgnore] public bool MissingBefore { get; init; }
}
public record HistorySnapshot(DateOnly PurchasedOn, DateOnly Today, decimal Price,
    bool HasPayments, IReadOnlyList<HistoryItem> Items)
{
    public IReadOnlyList<HistoryItem> Fills { get; init; } = [];
}

public interface ITransactionHistoryReader
{
    Task<HistorySnapshot?> ReadReportAsync(Guid owner, Guid vehicle, HistorySelection selection, CancellationToken ct);
    Task<HistorySnapshot?> ReadAsync(Guid owner, Guid vehicle, HistorySelection selection, CancellationToken ct);
}

public sealed class InvalidHistoryFilterException : Exception { }
