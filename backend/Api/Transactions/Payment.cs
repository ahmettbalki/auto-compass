namespace AutoCompass.Transactions;

public sealed class Payment
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public long Version { get; set; } = 1;
    public long Sequence { get; private set; }
    public Guid TransactionDraftId { get; init; }
    public TransactionDraft Draft { get; init; } = null!;
    public Guid VehicleId { get; init; }
    public DateOnly Date { get; set; }
    public decimal Amount { get; set; }
    public long? Odometer { get; set; }
    public Refueling? Refueling { get; init; }
    public Expense? Expense { get; init; }
}
