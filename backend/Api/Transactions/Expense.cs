namespace AutoCompass.Transactions;

public sealed class Expense
{
    public Guid PaymentId { get; init; }
    public required string Category { get; init; }
    public string? Business { get; init; }
    public string? Description { get; init; }
}
