namespace AutoCompass.Identity;

public sealed class EmailChallenge
{
    public Guid Id { get; set; }
    public Guid AccountId { get; set; }
    public Account Account { get; set; } = null!;
    public byte[] TokenHash { get; set; } = [];
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? ConsumedAt { get; set; }
    public DateTimeOffset? SupersededAt { get; set; }
    public DateTimeOffset? DeliveredAt { get; set; }
    public byte[]? ProtectedDeliveryPayload { get; set; }
    public int DeliveryAttempts { get; set; }
    public DateTimeOffset? NextDeliveryAt { get; set; }
}
