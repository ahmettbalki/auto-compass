namespace AutoCompass.Garage;

public sealed class PurchaseRecord
{
    public Guid Id { get; set; }
    public Guid VehicleId { get; set; }
    public DateOnly PurchasedOn { get; set; }
    public decimal Price { get; set; }
    public long Odometer { get; set; }
    public VehicleProfile Vehicle { get; set; } = null!;
}
