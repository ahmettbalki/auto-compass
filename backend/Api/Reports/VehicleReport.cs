using System.Globalization;
using System.Text.Json.Serialization;
using AutoCompass.Transactions;

namespace AutoCompass.Reports;

public sealed record VehicleReport(Guid VehicleId, DateOnly PurchasedOn, DateOnly Today, HistorySelection Selection,
    Dictionary<string, string> Categories, string RunningCents, string PurchasedMilliliters, FuelConsumption Consumption,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] string? PurchaseCents,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] string? TotalCents)
{
    public static VehicleReport Create(Guid vehicle, HistorySelection selection, HistorySnapshot snapshot)
    {
        var history = HistoryReport.Create(vehicle, selection, snapshot);
        var (start, end) = history.Selection.Bounds(snapshot.PurchasedOn, snapshot.Today)
            ?? throw new InvalidHistoryFilterException();
        var totals = snapshot.Items.GroupBy(x => x.Category).ToDictionary(g => g.Key,
            g => g.Sum(x => (decimal)x.AmountCents).ToString("0", CultureInfo.InvariantCulture));
        var purchased = snapshot.Fills.Where(f => f.Date >= start && f.Date <= end)
            .Sum(f => (decimal)f.Milliliters).ToString("0", CultureInfo.InvariantCulture);
        return new(vehicle, snapshot.PurchasedOn, snapshot.Today, history.Selection, totals, history.RunningCents,
            purchased, FuelConsumption.Calculate(snapshot.Fills, start, end), history.PurchaseCents, history.TotalCents);
    }
}
