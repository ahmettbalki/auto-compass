using System.Data;
using AutoCompass.Garage;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using System.Security.Cryptography;
using System.Text.Json;

namespace AutoCompass.Transactions;

public sealed record RefuelingResult(string? Error = null, RefuelingPreview? Preview = null,
    RefuelingView? Saved = null, bool Created = false);

public sealed class RefuelingService(TransactionsDbContext db, IVehiclePurchaseReader garage, TimeProvider clock,
    IDataProtectionProvider protection)
{
    // Allows for JSON escaping of all 160 text characters and Data Protection overhead.
    private const int MaxConfirmationTokenLength = 2048;
    private readonly IDataProtector confirmations = protection.CreateProtector("Transactions.Refueling.Separate.v1");

    private bool Matches(string? token, string binding)
    {
        if (string.IsNullOrEmpty(token)) return false;
        try { return confirmations.Unprotect(token) == binding; }
        catch (CryptographicException) { return false; }
    }

    private readonly PaymentHistory history = new(db);

    private IQueryable<Payment> Owned(Guid owner) => history.Owned(owner)
        .Include(x => x.Refueling).Where(x => x.Refueling != null);

    internal static RefuelingView View(Payment payment)
    {
        var fuel = payment.Refueling!;
        return new(payment.Id, payment.VehicleId, new(payment.Draft.DraftId, payment.Date,
            fuel.FuelType, (long)(fuel.Liters * 1000), (long)(payment.Amount * 100), fuel.Station,
            payment.Odometer, (long?)(fuel.UnitPrice * 10000), fuel.Tank, fuel.MissingBefore ? true : null), payment.Version);
    }

    public async Task<RefuelingList?> ListAsync(Guid owner, Guid vehicle, CancellationToken ct)
    {
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return null;
        await using var snapshot = await db.Database.BeginTransactionAsync(IsolationLevel.RepeatableRead, ct);
        var rows = await Owned(owner).Where(x => x.VehicleId == vehicle)
            .OrderByDescending(x => x.Date).ThenByDescending(x => x.Sequence).ToListAsync(ct);
        var current = await history.Current(owner, vehicle, purchase.Odometer, ct);
        await snapshot.CommitAsync(ct);
        return new(RefuelingRules.Today(clock), purchase.PurchasedOn, current, rows.Select(View).ToList());
    }

    public async Task<RefuelingView?> FindAsync(Guid owner, Guid vehicle, Guid id, CancellationToken ct)
    {
        if (await garage.ReadAsync(owner, vehicle, ct) is null) return null;
        var row = await Owned(owner).SingleOrDefaultAsync(x => x.VehicleId == vehicle && x.Id == id, ct);
        return row is null ? null : View(row);
    }

    public Task<RefuelingResult> PreviewAsync(Guid owner, Guid vehicle, RefuelingInput input, CancellationToken ct) =>
        ProcessAsync(owner, vehicle, input, null, ct);

    public Task<RefuelingResult> SaveAsync(Guid owner, Guid vehicle, RefuelingConfirmation confirmation,
        CancellationToken ct) => ProcessAsync(owner, vehicle, confirmation.Input, confirmation, ct);

    private async Task<RefuelingResult> ProcessAsync(Guid owner, Guid vehicle, RefuelingInput raw,
        RefuelingConfirmation? confirmation, CancellationToken ct)
    {
        var save = confirmation is not null;
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return new("not_found");
        if (raw is null || confirmation?.ConfirmationToken is { Length: > MaxConfirmationTokenLength })
            return new("invalid_request");
        var input = RefuelingRules.Clean(raw);
        if (RefuelingRules.Validate(input, purchase.PurchasedOn, RefuelingRules.Today(clock)) is { } error)
            return new(error);

        await using var transaction = save ? await db.Database.BeginTransactionAsync(ct) : null;
        if (save) await history.Lock(input.DraftId, vehicle, ct);

        var existing = await history.Existing(owner, input.DraftId, ct);
        if (existing is not null)
        {
            if (existing.Refueling is null) return new("draft_conflict");
            var previous = View(existing);
            return previous.VehicleId == vehicle && previous.Input == (input with { MissingBefore = input.MissingBefore == true ? true : null })
                ? new(Saved: previous) : new("draft_conflict");
        }

        if (await history.Consumed(owner, input.DraftId, ct)) return new("draft_conflict");
        if (!await history.Fits(owner, vehicle, input.Date, input.Odometer, purchase.Odometer, ct))
            return new("invalid_odometer");
        var key = RefuelingRules.StationKey(input.Station);
        var liters = input.Milliliters / 1000m;
        var amount = input.AmountCents / 100m;
        var match = await history.Duplicate(owner, vehicle, input, null, ct);
        var binding = match is null ? null : JsonSerializer.Serialize(new { owner, vehicle, input, previous = match.Id, match.Version });
        RefuelingPreview Preview() => new(RefuelingRules.CalculatedCents(input), match is null ? null : View(match),
            binding is null ? null : confirmations.Protect(binding));
        if (confirmation is null) return new(Preview: Preview());
        if (match?.Id != confirmation.SeparateFrom ||
            (binding is null ? confirmation.ConfirmationToken is not null : !Matches(confirmation.ConfirmationToken, binding)))
            return new("duplicate_changed", Preview());

        var payment = new Payment
        {
            Draft = new TransactionDraft { AccountId = owner, DraftId = input.DraftId },
            VehicleId = vehicle, Date = input.Date, Amount = amount, Odometer = input.Odometer,
            Refueling = new Refueling
            {
                FuelType = input.FuelType!, Liters = liters, UnitPrice = input.UnitPriceTenThousandths / 10000m,
                Station = input.Station, StationKey = key, Tank = input.Tank!,
                MissingBefore = input.MissingBefore ?? false
            }
        };
        db.Payments.Add(payment);
        await db.SaveChangesAsync(ct);
        await transaction!.CommitAsync(ct);
        return new(Saved: View(payment), Created: true);
    }
}
