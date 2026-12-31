namespace AutoCompass.Transactions;

// A receipt survives deletion. Never retain the previous form or payment amount.
public sealed class PaymentChange
{
    public Guid AccountId { get; init; }
    public Guid RequestId { get; init; }
    public Guid VehicleId { get; init; }
    public Guid PaymentId { get; init; }
    public bool Deleted { get; init; }
    public required string Fingerprint { get; init; }
}
