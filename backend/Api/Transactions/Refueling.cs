namespace AutoCompass.Transactions;

public sealed class Refueling
{
    public Guid PaymentId { get; init; }
    public required string FuelType { get; set; }
    public decimal Liters { get; set; }
    public decimal? UnitPrice { get; set; }
    public string? Station { get; set; }
    public required string StationKey { get; set; }
    public bool MissingBefore { get; set; }
    public required string Tank { get; set; }
}
