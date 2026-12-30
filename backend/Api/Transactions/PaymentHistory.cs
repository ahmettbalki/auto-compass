using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Transactions;

internal sealed class PaymentHistory(TransactionsDbContext db)
{
    public IQueryable<Payment> Owned(Guid owner) => db.Payments.AsNoTracking()
        .Include(x => x.Draft).Where(x => x.Draft.AccountId == owner);

    public Task<Payment?> Existing(Guid owner, Guid draft, CancellationToken ct) =>
        Owned(owner).Include(x => x.Refueling).Include(x => x.Expense)
            .SingleOrDefaultAsync(x => x.Draft.DraftId == draft, ct);

    public Task<bool> Consumed(Guid owner, Guid draft, CancellationToken ct) =>
        db.Drafts.AnyAsync(x => x.AccountId == owner && x.DraftId == draft, ct);

    // Every writer takes these transaction-scoped locks in the same order, across payment types.
    public async Task Lock(Guid draft, Guid vehicle, CancellationToken ct)
    {
        static int Key(Guid id) =>
            System.Buffers.Binary.BinaryPrimitives.ReadInt32LittleEndian(id.ToByteArray().AsSpan(12));
        await db.Database.ExecuteSqlInterpolatedAsync($"SELECT pg_advisory_xact_lock(1, {Key(draft)})", ct);
        await db.Database.ExecuteSqlInterpolatedAsync($"SELECT pg_advisory_xact_lock(2, {Key(vehicle)})", ct);
    }

    private IQueryable<Payment> Readings(Guid owner, Guid vehicle) =>
        Owned(owner).Where(x => x.VehicleId == vehicle && x.Odometer != null);

    private static Task<long?> Last(IQueryable<Payment> rows, CancellationToken ct) =>
        rows.OrderByDescending(x => x.Date).ThenByDescending(x => x.Odometer)
            .Select(x => x.Odometer).FirstOrDefaultAsync(ct);

    public async Task<long> Current(Guid owner, Guid vehicle, long initial, CancellationToken ct) =>
        await Last(Readings(owner, vehicle), ct) ?? initial;

    public async Task<bool> Fits(Guid owner, Guid vehicle, DateOnly date, long? value, long initial, CancellationToken ct)
    {
        if (value is null) return true;
        var known = Readings(owner, vehicle);
        var lower = await Last(known.Where(x => x.Date < date), ct);
        var upper = await known.Where(x => x.Date > date).OrderBy(x => x.Date)
            .ThenBy(x => x.Odometer).Select(x => x.Odometer).FirstOrDefaultAsync(ct);
        return RefuelingRules.Fits(value, lower ?? initial, upper);
    }
}
