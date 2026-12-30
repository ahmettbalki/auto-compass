namespace AutoCompass.Transactions;

public sealed class Payment
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public long Version { get; set; } = 1;
    public long Sequence { get; private set; }
    public Guid TransactionDraftId { get; init; }
    public TransactionDraft Draft { get; init; } = null!;
    public Guid VehicleId { get; init; }
    public DateOnly Date { get; init; }
    public decimal Amount { get; init; }
    public long? Odometer { get; init; }
    public Refueling? Refueling { get; init; }
    public Expense? Expense { get; init; }
}
