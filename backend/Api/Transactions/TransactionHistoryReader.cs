using System.Data;
using AutoCompass.Garage;
using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Transactions;

public sealed class TransactionHistoryReader(TransactionsDbContext db, IVehiclePurchaseReader garage,
    TimeProvider clock) : ITransactionHistoryReader
{
    public Task<HistorySnapshot?> ReadAsync(Guid owner, Guid vehicle, HistorySelection selection,
        CancellationToken ct) => Read(owner, vehicle, selection, false, ct);

    public Task<HistorySnapshot?> ReadReportAsync(Guid owner, Guid vehicle, HistorySelection selection,
        CancellationToken ct) => Read(owner, vehicle, selection, true, ct);

    private async Task<HistorySnapshot?> Read(Guid owner, Guid vehicle, HistorySelection selection,
        bool report, CancellationToken ct)
    {
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return null;
        if (report && selection.Category != "all") throw new InvalidHistoryFilterException();
        var today = RefuelingRules.Today(clock);
        var (start, end) = selection.Bounds(purchase.PurchasedOn, today) ?? throw new InvalidHistoryFilterException();

        await using var snapshot = await db.Database.BeginTransactionAsync(IsolationLevel.RepeatableRead, ct);
        var payments = new PaymentHistory(db).Owned(owner)
            .Where(p => p.VehicleId == vehicle && (p.Refueling != null || p.Expense != null));
        var selected = payments.Where(p => p.Date >= start && p.Date <= end);
        if (selection.Category == "fuel") selected = selected.Where(p => p.Refueling != null);
        else if (selection.Category != "all")
            selected = selected.Where(p => p.Expense != null && p.Expense.Category == selection.Category);

        var items = await selected.OrderByDescending(p => p.Date).ThenByDescending(p => p.Sequence)
            .Select(p => new HistoryItem(p.Id, p.Date, p.Refueling != null ? "fuel" : p.Expense!.Category,
                (long)(p.Amount * 100m))).ToListAsync(ct);
        var any = items.Count != 0 || await payments.AnyAsync(ct);
        // Include the open interval that started before the selected period.
        IReadOnlyList<HistoryItem> fills = [];
        if (report)
        {
            fills = await payments.Where(p => p.Refueling != null && p.Date <= end)
                .OrderBy(p => p.Date).ThenBy(p => p.Sequence)
                .Select(p => new HistoryItem(p.Id, p.Date, "fuel", (long)(p.Amount * 100m))
                {
                    Tank = p.Refueling!.Tank, Odometer = p.Odometer, FuelType = p.Refueling.FuelType,
                    Milliliters = (long)(p.Refueling.Liters * 1000m), MissingBefore = p.Refueling.MissingBefore
                }).ToListAsync(ct);
        }
        await snapshot.CommitAsync(ct);
        return new(purchase.PurchasedOn, today, purchase.Price, any, items) { Fills = fills };
    }
}
