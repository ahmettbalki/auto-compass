using System.Data;
using AutoCompass.Garage;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using System.Security.Cryptography;
using System.Text.Json;

namespace AutoCompass.Transactions;

public sealed class ExpenseService(TransactionsDbContext db, IVehiclePurchaseReader garage, TimeProvider clock,
    IDataProtectionProvider protection)
{
    // The token protects a fixed-size digest, independent of the length of user text.
    private const int MaxConfirmationTokenLength = 2048;
    private readonly IDataProtector confirmations = protection.CreateProtector("Transactions.Expense.Separate.v1");

    private bool Matches(string? token, string binding)
    {
        if (string.IsNullOrEmpty(token)) return false;
        try { return confirmations.Unprotect(token) == binding; }
        catch (CryptographicException) { return false; }
    }

    private readonly PaymentHistory history = new(db);

    private IQueryable<Payment> Owned(Guid owner) => history.Owned(owner)
        .Include(x => x.Expense).Where(x => x.Expense != null);

    internal static ExpenseView View(Payment payment)
    {
        var expense = payment.Expense!;
        return new(payment.Id, payment.VehicleId, new(payment.Draft.DraftId, payment.Date,
            expense.Category, (long)(payment.Amount * 100), expense.Business, payment.Odometer, expense.Description), payment.Version);
    }

    public async Task<ExpenseList?> ListAsync(Guid owner, Guid vehicle, CancellationToken ct)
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

    public async Task<ExpenseView?> FindAsync(Guid owner, Guid vehicle, Guid id, CancellationToken ct)
    {
        if (await garage.ReadAsync(owner, vehicle, ct) is null) return null;
        var row = await Owned(owner).SingleOrDefaultAsync(x => x.VehicleId == vehicle && x.Id == id, ct);
        return row is null ? null : View(row);
    }

    public Task<ExpenseResult> PreviewAsync(Guid owner, Guid vehicle, ExpenseInput input, CancellationToken ct) =>
        ProcessAsync(owner, vehicle, input, null, ct);

    public Task<ExpenseResult> SaveAsync(Guid owner, Guid vehicle, ExpenseConfirmation confirmation,
        CancellationToken ct) => ProcessAsync(owner, vehicle, confirmation.Input, confirmation, ct);

    private async Task<ExpenseResult> ProcessAsync(Guid owner, Guid vehicle, ExpenseInput raw,
        ExpenseConfirmation? confirmation, CancellationToken ct)
    {
        var save = confirmation is not null;
        var purchase = await garage.ReadAsync(owner, vehicle, ct);
        if (purchase is null) return new("not_found");
        if (raw is null || confirmation?.ConfirmationToken is { Length: > MaxConfirmationTokenLength })
            return new("invalid_request");
        var input = ExpenseRules.Clean(raw);
        if (ExpenseRules.Validate(input, purchase.PurchasedOn, RefuelingRules.Today(clock)) is { } error)
            return new(error);

        await using var transaction = save ? await db.Database.BeginTransactionAsync(ct) : null;
        if (save) await history.Lock(input.DraftId, vehicle, ct);

        var existing = await history.Existing(owner, input.DraftId, ct);
        if (existing is not null)
        {
            if (existing.Expense is null) return new("draft_conflict");
            var previous = View(existing);
            return previous.VehicleId == vehicle && previous.Input == input
                ? new(Saved: previous) : new("draft_conflict");
        }

        if (await history.Consumed(owner, input.DraftId, ct)) return new("draft_conflict");
        if (!await history.Fits(owner, vehicle, input.Date, input.Odometer, purchase.Odometer, ct))
            return new("invalid_odometer");
        var amount = input.AmountCents / 100m;
        var match = await history.Duplicate(owner, vehicle, input, null, ct);
        var binding = match is null ? null : Convert.ToHexString(SHA256.HashData(
            JsonSerializer.SerializeToUtf8Bytes(new { owner, vehicle, input, previous = match.Id, match.Version })));
        ExpensePreview Preview() => new(match is null ? null : View(match),
            binding is null ? null : confirmations.Protect(binding));
        if (confirmation is null) return new(Preview: Preview());
        if (match?.Id != confirmation.SeparateFrom ||
            (binding is null ? confirmation.ConfirmationToken is not null : !Matches(confirmation.ConfirmationToken, binding)))
            return new("duplicate_changed", Preview());

        var payment = new Payment
        {
            Draft = new TransactionDraft { AccountId = owner, DraftId = input.DraftId },
            VehicleId = vehicle, Date = input.Date, Amount = amount, Odometer = input.Odometer,
            Expense = new Expense
            {
                Category = input.Category!, Business = input.Business, Description = input.Description
            }
        };
        db.Payments.Add(payment);
        await db.SaveChangesAsync(ct);
        await transaction!.CommitAsync(ct);
        return new(Saved: View(payment), Created: true);
    }
}
