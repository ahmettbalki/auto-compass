using System.Globalization;
using System.Text.Json.Serialization;
using AutoCompass.Transactions;

namespace AutoCompass.Reports;

public record HistoryReport(Guid VehicleId, DateOnly PurchasedOn, DateOnly Today, HistorySelection Selection,
    bool HasPayments, IReadOnlyList<HistoryItem> Items, string RunningCents,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] string? PurchaseCents,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] string? TotalCents)
{
    public static HistoryReport Create(Guid vehicle, HistorySelection selection, HistorySnapshot snapshot)
    {
        static string Cents(decimal value) => value.ToString("0", CultureInfo.InvariantCulture);
        var running = snapshot.Items.Sum(row => (decimal)row.AmountCents);
        var lifetime = selection.Period == "lifetime";
        var price = snapshot.Price * 100m;
        if (selection.Period == "month" && selection.Month is null)
            selection = selection with { Month = snapshot.Today.ToString("yyyy-MM", CultureInfo.InvariantCulture) };
        return new(vehicle, snapshot.PurchasedOn, snapshot.Today, selection, snapshot.HasPayments,
            snapshot.Items, Cents(running), lifetime ? Cents(price) : null, lifetime ? Cents(price + running) : null);
    }
}
