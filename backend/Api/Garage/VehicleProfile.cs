namespace AutoCompass.Garage;

public sealed class VehicleProfile
{
    public Guid Id { get; set; }
    public Guid AccountId { get; set; }
    public Guid RequestId { get; set; }
    public string RequestHash { get; set; } = "";
    public string Brand { get; set; } = "";
    public string Model { get; set; } = "";
    public int ModelYear { get; set; }
    public string FuelType { get; set; } = "";
    public string? Plate { get; set; }
    public string? Engine { get; set; }
    public string? Transmission { get; set; }
    public DateTime CreatedAt { get; set; }
    public PurchaseRecord Purchase { get; set; } = null!;
}
