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

    private IQueryable<Payment> Owned(Guid owner) => db.Payments.AsNoTracking()
        .Include(x => x.Draft).Include(x => x.Refueling).Where(x => x.Draft.AccountId == owner);

    private static RefuelingView View(Payment payment)
    {
        var fuel = payment.Refueling;
        return new(payment.Id, payment.VehicleId, new(payment.Draft.DraftId, payment.Date,
            fuel.FuelType, (long)(fuel.Liters * 1000), (long)(payment.Amount * 100), fuel.Station,
            payment.Odometer, (long?)(fuel.UnitPrice * 10000), fuel.Tank));
    }

    public async Task<RefuelingList?> ListAsync(Guid owner, Guid vehicle, CancellationToken ct)
    {
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return null;
        var rows = await Owned(owner).Where(x => x.VehicleId == vehicle)
            .OrderByDescending(x => x.Date).ThenByDescending(x => x.Sequence).ToListAsync(ct);
        var current = rows.Where(x => x.Odometer.HasValue).OrderByDescending(x => x.Date)
            .ThenByDescending(x => x.Odometer).FirstOrDefault()?.Odometer ?? purchase.Odometer;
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
        if (save)
        {
            // Separate lock namespaces. Every writer takes the draft lock first, even across vehicles.
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT pg_advisory_xact_lock(1, {HashCodeForLock(input.DraftId)})", ct);
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT pg_advisory_xact_lock(2, {HashCodeForLock(vehicle)})", ct);
        }

        var existing = await Owned(owner).SingleOrDefaultAsync(x => x.Draft.DraftId == input.DraftId, ct);
        if (existing is not null)
        {
            var previous = View(existing);
            return previous.VehicleId == vehicle && previous.Input == input
                ? new(Saved: previous) : new("draft_conflict");
        }

        var rows = Owned(owner).Where(x => x.VehicleId == vehicle);
        if (input.Odometer.HasValue)
        {
            var known = rows.Where(x => x.Odometer != null);
            var lower = await known.Where(x => x.Date < input.Date).OrderByDescending(x => x.Date)
                .ThenByDescending(x => x.Odometer).Select(x => x.Odometer).FirstOrDefaultAsync(ct);
            var upper = await known.Where(x => x.Date > input.Date).OrderBy(x => x.Date)
                .ThenBy(x => x.Odometer).Select(x => x.Odometer).FirstOrDefaultAsync(ct);
            if (!RefuelingRules.Fits(input.Odometer, lower ?? purchase.Odometer, upper))
                return new("invalid_odometer");
        }
        var key = RefuelingRules.StationKey(input.Station);
        var liters = input.Milliliters / 1000m;
        var amount = input.AmountCents / 100m;
        var match = await rows.Where(x => x.Date == input.Date && x.Amount == amount &&
            x.Refueling.Liters == liters && x.Refueling.StationKey == key)
            .OrderByDescending(x => x.Sequence).FirstOrDefaultAsync(ct);
        var binding = match is null ? null : JsonSerializer.Serialize(new { owner, vehicle, input, previous = match.Id });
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
                Station = input.Station, StationKey = key, Tank = input.Tank!
            }
        };
        db.Payments.Add(payment);
        await db.SaveChangesAsync(ct);
        await transaction!.CommitAsync(ct);
        return new(Saved: View(payment), Created: true);
    }

    private static int HashCodeForLock(Guid id) =>
        System.Buffers.Binary.BinaryPrimitives.ReadInt32LittleEndian(id.ToByteArray().AsSpan(12));
}
