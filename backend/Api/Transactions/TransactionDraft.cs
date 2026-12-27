namespace AutoCompass.Transactions;

public sealed class TransactionDraft
{
    public Guid Id { get; init; } = Guid.CreateVersion7();
    public Guid AccountId { get; init; }
    public Guid DraftId { get; init; }
    public Payment Payment { get; init; } = null!;
}
