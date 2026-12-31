using AutoCompass.Garage;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using System.Security.Cryptography;
using System.Text.Json;

namespace AutoCompass.Transactions;

public sealed class PaymentChangeService(TransactionsDbContext db, IVehiclePurchaseReader garage,
    TimeProvider clock, IDataProtectionProvider protection)
{
    private readonly PaymentHistory history = new(db);
    private readonly IDataProtector confirmations = protection.CreateProtector("Transactions.Edit.Separate.v1");

    private Task<bool> DeletedAsync(Guid owner, Guid vehicle, Guid id, CancellationToken ct) =>
        db.Changes.AnyAsync(x => x.AccountId == owner && x.VehicleId == vehicle &&
            x.PaymentId == id && x.Deleted, ct);

    internal async Task<bool> WasDeletedAsync(Guid owner, Guid vehicle, Guid id, CancellationToken ct) =>
        await garage.ReadAsync(owner, vehicle, ct) is not null && await DeletedAsync(owner, vehicle, id, ct);

    public Task<PaymentChangeResult> PreviewAsync(Guid owner, Guid vehicle, Guid id, PaymentEdit edit,
        CancellationToken ct) => Process(owner, vehicle, id, edit, null, null, ct);

    public Task<PaymentChangeResult> EditAsync(Guid owner, Guid vehicle, Guid id, EditConfirmation confirmation,
        CancellationToken ct) => Process(owner, vehicle, id, confirmation.Edit, confirmation, null, ct);

    public Task<PaymentChangeResult> DeleteAsync(Guid owner, Guid vehicle, Guid id, DeleteConfirmation confirmation,
        CancellationToken ct) => Process(owner, vehicle, id, null, null, confirmation, ct);

    private static string Digest<T>(T value) =>
        Convert.ToHexString(SHA256.HashData(JsonSerializer.SerializeToUtf8Bytes(value)));

    private static PaymentSnapshot Snapshot(Payment row) => new(row.Id, row.Version,
        row.Expense is null ? null : ExpenseService.View(row).Input,
        row.Refueling is null ? null : RefuelingService.View(row).Input);

    private async Task<PaymentChangeResult> Process(Guid owner, Guid vehicle, Guid id, PaymentEdit? edit,
        EditConfirmation? save, DeleteConfirmation? deletion, CancellationToken ct)
    {
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return new("not_found");
        var request = save?.RequestId ?? deletion?.RequestId;
        var version = deletion?.Version ?? edit?.Version;
        if (request == Guid.Empty || version is null or <= 0 || deletion is { ConfirmDelete: false } ||
            save?.ConfirmationToken is { Length: > 2048 }) return new("invalid_request");

        await using var transaction = request.HasValue ? await db.Database.BeginTransactionAsync(ct) : null;
        string? fingerprint = null;
        if (request is Guid key)
        {
            // Use the draft lock namespace for the operation key, then serialize all writers on the vehicle.
            await history.Lock(key, vehicle, ct);
            fingerprint = Digest(new { owner, vehicle, id, save, deletion });
            var receipt = await db.Changes.AsNoTracking()
                .SingleOrDefaultAsync(x => x.AccountId == owner && x.RequestId == key, ct);
            if (receipt is not null)
            {
                if (receipt.VehicleId != vehicle || receipt.PaymentId != id) return new("not_found");
                return receipt.Fingerprint == fingerprint
                    ? new(Applied: true, Replayed: true) : new("request_conflict");
            }
        }

        var rows = history.Details(owner);
        if (request.HasValue) rows = rows.AsTracking();
        var row = await rows.SingleOrDefaultAsync(x => x.VehicleId == vehicle && x.Id == id, ct);
        if (row is null)
        {
            var deleted = await DeletedAsync(owner, vehicle, id, ct);
            return new(deleted ? "deleted" : "not_found");
        }
        if (row.Version != version) return new("version_conflict", Snapshot(row));

        if (deletion is not null) db.Payments.Remove(row);
        else
        {
            var result = await CheckEdit(owner, row, purchase, edit!, save, ct);
            if (result.Error is not null || save is null) return result;
            row.Version++;
        }

        db.Changes.Add(new PaymentChange
        {
            AccountId = owner, VehicleId = vehicle, PaymentId = id, RequestId = request!.Value,
            Deleted = deletion is not null, Fingerprint = fingerprint!
        });
        await db.SaveChangesAsync(ct);
        await transaction!.CommitAsync(ct);
        return new(Applied: true);
    }

    private async Task<PaymentChangeResult> CheckEdit(Guid owner, Payment row, VehiclePurchase purchase,
        PaymentEdit edit, EditConfirmation? save, CancellationToken ct)
    {
        var today = RefuelingRules.Today(clock);
        var vehicle = row.VehicleId;
        var expense = edit.Expense is null ? null : ExpenseRules.Clean(edit.Expense);
        var fuel = edit.Refueling is null ? null : RefuelingRules.Clean(edit.Refueling);
        if ((expense is null) == (fuel is null) || (expense is null) != (row.Expense is null) ||
            (fuel is null) != (row.Refueling is null) ||
            (expense?.DraftId ?? fuel?.DraftId) != row.Draft.DraftId) return new("invalid_request");

        var error = expense is not null ? ExpenseRules.Validate(expense, purchase.PurchasedOn, today)
            : RefuelingRules.Validate(fuel!, purchase.PurchasedOn, today);
        if (error is not null) return new(error);
        var date = expense?.Date ?? fuel!.Date;
        var km = expense?.Odometer ?? fuel?.Odometer;
        if (!await history.Fits(owner, vehicle, date, km, purchase.Odometer, ct, row.Id))
            return new("invalid_odometer");

        var match = expense is not null ? await history.Duplicate(owner, vehicle, expense, row.Id, ct)
            : await history.Duplicate(owner, vehicle, fuel!, row.Id, ct);
        var previous = match is null ? null : Snapshot(match);
        var binding = previous is null ? null : Digest(new { owner, vehicle, current = Snapshot(row), edit, previous });
        EditPreview Preview() => new(fuel is null ? null : RefuelingRules.CalculatedCents(fuel), previous,
            binding is null ? null : confirmations.Protect(binding));
        if (save is null) return new(Preview: Preview());
        if (save.SeparateFrom != match?.Id || !Matches(save.ConfirmationToken, binding))
            return new("duplicate_changed", Preview: Preview());

        row.Date = date;
        row.Odometer = km;
        row.Amount = (expense?.AmountCents ?? fuel!.AmountCents) / 100m;
        if (expense is not null)
        {
            var detail = row.Expense!;
            detail.Category = expense.Category!;
            detail.Business = expense.Business;
            detail.Description = expense.Description;
        }
        else
        {
            var detail = row.Refueling!;
            detail.FuelType = fuel!.FuelType!;
            detail.Liters = fuel.Milliliters / 1000m;
            detail.UnitPrice = fuel.UnitPriceTenThousandths / 10000m;
            detail.Station = fuel.Station;
            detail.StationKey = RefuelingRules.StationKey(fuel.Station);
            detail.Tank = fuel.Tank!;
            if (fuel.MissingBefore is bool missing) detail.MissingBefore = missing;
        }
        return new();
    }

    private bool Matches(string? token, string? binding)
    {
        if (binding is null) return token is null;
        if (string.IsNullOrEmpty(token)) return false;
        try { return confirmations.Unprotect(token) == binding; }
        catch (CryptographicException) { return false; }
    }
}
