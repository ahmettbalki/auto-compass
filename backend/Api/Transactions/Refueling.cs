namespace AutoCompass.Transactions;

public sealed class Refueling
{
    public Guid PaymentId { get; init; }
    public required string FuelType { get; init; }
    public decimal Liters { get; init; }
    public decimal? UnitPrice { get; init; }
    public string? Station { get; init; }
    public required string StationKey { get; init; }
    public required string Tank { get; init; }
}
