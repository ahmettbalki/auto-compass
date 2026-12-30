using System.Data;
using AutoCompass.Garage;
using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Transactions;

public sealed class TransactionHistoryReader(TransactionsDbContext db, IVehiclePurchaseReader garage,
    TimeProvider clock) : ITransactionHistoryReader
{
    public async Task<HistorySnapshot?> ReadAsync(Guid owner, Guid vehicle, HistorySelection selection,
        CancellationToken ct)
    {
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return null;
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
        await snapshot.CommitAsync(ct);
        return new(purchase.PurchasedOn, today, purchase.Price, any, items);
    }
}
