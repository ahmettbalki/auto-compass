namespace AutoCompass.Garage;

public sealed record VehiclePurchase(DateOnly PurchasedOn, long Odometer, decimal Price);

public interface IVehiclePurchaseReader
{
    Task<VehiclePurchase?> ReadAsync(Guid accountId, Guid vehicleId, CancellationToken ct);
}
