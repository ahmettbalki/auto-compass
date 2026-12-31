using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Transactions;

public sealed class PaymentHistory(TransactionsDbContext db)
{
    internal IQueryable<Payment> Owned(Guid owner) => db.Payments.AsNoTracking()
        .Include(x => x.Draft).Where(x => x.Draft.AccountId == owner);

    internal IQueryable<Payment> Details(Guid owner) => Owned(owner).Include(x => x.Refueling).Include(x => x.Expense);

    internal Task<Payment?> Existing(Guid owner, Guid draft, CancellationToken ct) =>
        Details(owner)
            .SingleOrDefaultAsync(x => x.Draft.DraftId == draft, ct);

    internal Task<bool> Consumed(Guid owner, Guid draft, CancellationToken ct) =>
        db.Drafts.AnyAsync(x => x.AccountId == owner && x.DraftId == draft, ct);

    // Every writer takes these transaction-scoped locks in the same order, across payment types.
    internal async Task Lock(Guid draft, Guid vehicle, CancellationToken ct)
    {
        static int Key(Guid id) =>
            System.Buffers.Binary.BinaryPrimitives.ReadInt32LittleEndian(id.ToByteArray().AsSpan(12));
        await db.Database.ExecuteSqlInterpolatedAsync($"SELECT pg_advisory_xact_lock(1, {Key(draft)})", ct);
        await db.Database.ExecuteSqlInterpolatedAsync($"SELECT pg_advisory_xact_lock(2, {Key(vehicle)})", ct);
    }

    private IQueryable<Payment> Others(Guid owner, Guid vehicle, Guid? editing)
    {
        var rows = Owned(owner).Where(x => x.VehicleId == vehicle);
        return editing is Guid id ? rows.Where(x => x.Id != id) : rows;
    }

    public Task<Payment?> Duplicate(Guid owner, Guid vehicle, ExpenseInput input, Guid? editing, CancellationToken ct)
    {
        var amount = input.AmountCents / 100m;
        return Others(owner, vehicle, editing).Include(x => x.Expense)
            .Where(x => x.Date == input.Date && x.Amount == amount &&
                x.Expense != null && x.Expense.Category == input.Category)
            .OrderByDescending(x => x.Sequence).FirstOrDefaultAsync(ct);
    }

    public Task<Payment?> Duplicate(Guid owner, Guid vehicle, RefuelingInput input, Guid? editing, CancellationToken ct)
    {
        var key = RefuelingRules.StationKey(input.Station);
        var liters = input.Milliliters / 1000m;
        var amount = input.AmountCents / 100m;
        return Others(owner, vehicle, editing).Include(x => x.Refueling)
            .Where(x => x.Date == input.Date && x.Amount == amount && x.Refueling != null &&
                x.Refueling.Liters == liters && x.Refueling.StationKey == key)
            .OrderByDescending(x => x.Sequence).FirstOrDefaultAsync(ct);
    }

    private IQueryable<Payment> Readings(Guid owner, Guid vehicle, Guid? editing = null) =>
        Others(owner, vehicle, editing).Where(x => x.Odometer != null);

    private static Task<long?> Last(IQueryable<Payment> rows, CancellationToken ct) =>
        rows.OrderByDescending(x => x.Date).ThenByDescending(x => x.Odometer)
            .Select(x => x.Odometer).FirstOrDefaultAsync(ct);

    public async Task<long> Current(Guid owner, Guid vehicle, long initial, CancellationToken ct) =>
        await Last(Readings(owner, vehicle), ct) ?? initial;

    public async Task<bool> Fits(Guid owner, Guid vehicle, DateOnly date, long? value, long initial,
        CancellationToken ct, Guid? editing = null)
    {
        if (value is null) return true;
        var known = Readings(owner, vehicle, editing);
        var lower = await Last(known.Where(x => x.Date < date), ct);
        var upper = await known.Where(x => x.Date > date).OrderBy(x => x.Date)
            .ThenBy(x => x.Odometer).Select(x => x.Odometer).FirstOrDefaultAsync(ct);
        return RefuelingRules.Fits(value, lower ?? initial, upper);
    }
}
