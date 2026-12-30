using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace AutoCompass.Garage;

public sealed record CreateVehicleRequest(
    Guid RequestId, string? Brand, string? Model, int ModelYear, string? FuelType,
    string? Plate, string? Engine, string? Transmission, DateOnly PurchasedOn,
    long PriceCents, [property: JsonRequired] long Odometer);

public sealed record VehicleView(
    Guid Id, string Brand, string Model, int ModelYear, string FuelType,
    string? Plate, string? Engine, string? Transmission, DateOnly PurchasedOn,
    long PriceCents, long Odometer);

public sealed record GarageCreateResult(VehicleView? Vehicle, string? Error, bool Created);

public sealed class GarageService(GarageDbContext db, TimeProvider clock) : IVehiclePurchaseReader
{
    public Task<VehiclePurchase?> ReadAsync(Guid accountId, Guid vehicleId, CancellationToken ct) =>
        db.Vehicles.AsNoTracking()
            .Where(v => v.Id == vehicleId && v.AccountId == accountId)
            .Select(v => new VehiclePurchase(v.Purchase.PurchasedOn, v.Purchase.Odometer, v.Purchase.Price))
            .SingleOrDefaultAsync(ct);

    private static readonly TimeZoneInfo Istanbul = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");

    private static string? Clean(string? value) => value?.Trim();

    private static bool Valid(string? value, int max, bool required) =>
        (value is not null || !required) && (value is null || (value.Length > 0 && value.Length <= max));

    private static VehicleView View(VehicleProfile vehicle) => new(
        vehicle.Id, vehicle.Brand, vehicle.Model, vehicle.ModelYear, vehicle.FuelType,
        vehicle.Plate, vehicle.Engine, vehicle.Transmission, vehicle.Purchase.PurchasedOn,
        checked((long)(vehicle.Purchase.Price * 100)), vehicle.Purchase.Odometer);

    public async Task<IReadOnlyList<VehicleView>> ListAsync(Guid accountId, CancellationToken ct) =>
        (await db.Vehicles.AsNoTracking().Include(x => x.Purchase)
            .Where(x => x.AccountId == accountId).OrderBy(x => x.CreatedAt).ThenBy(x => x.Id)
            .ToListAsync(ct)).Select(View).ToArray();

    public async Task<VehicleView?> FindAsync(Guid accountId, Guid vehicleId, CancellationToken ct)
    {
        var vehicle = await db.Vehicles.AsNoTracking().Include(x => x.Purchase)
            .SingleOrDefaultAsync(x => x.Id == vehicleId && x.AccountId == accountId, ct);
        return vehicle is null ? null : View(vehicle);
    }

    public async Task<GarageCreateResult> CreateAsync(Guid accountId, CreateVehicleRequest input, CancellationToken ct)
    {
        var brand = Clean(input.Brand);
        var model = Clean(input.Model);
        var fuel = Clean(input.FuelType);
        var plate = Clean(input.Plate);
        var engine = Clean(input.Engine);
        var transmission = Clean(input.Transmission);
        if (plate?.Length == 0) plate = null;
        if (engine?.Length == 0) engine = null;
        if (transmission?.Length == 0) transmission = null;
        var localToday = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), Istanbul).DateTime);
        if (input.RequestId == Guid.Empty || !Valid(brand, 100, true) || !Valid(model, 100, true) ||
            !Valid(fuel, 40, true) || !Valid(plate, 20, false) || !Valid(engine, 100, false) ||
            !Valid(transmission, 50, false) || input.ModelYear < 1886 ||
            input.ModelYear > localToday.Year + 1 || input.PurchasedOn == default ||
            input.PurchasedOn > localToday || input.PriceCents <= 0 ||
            input.PriceCents > 999999999999999999L ||
            input.Odometer < 0)
            return new(null, "invalid_vehicle", false);

        var hashValue = JsonSerializer.Serialize(new
        {
            brand, model, input.ModelYear, fuel, plate, engine, transmission,
            input.PurchasedOn, input.PriceCents, input.Odometer
        });
        var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(hashValue)));
        async Task<GarageCreateResult> ExistingAsync()
        {
            var existing = await db.Vehicles.AsNoTracking().Include(x => x.Purchase)
                .SingleOrDefaultAsync(x => x.AccountId == accountId && x.RequestId == input.RequestId, ct);
            return existing is null ? new(null, "conflict", false)
                : existing.RequestHash == hash ? new(View(existing), null, false)
                : new(null, "request_conflict", false);
        }

        if (await db.Vehicles.AsNoTracking().AnyAsync(x => x.AccountId == accountId && x.RequestId == input.RequestId, ct))
            return await ExistingAsync();

        var vehicle = new VehicleProfile
        {
            Id = Guid.CreateVersion7(), AccountId = accountId, RequestId = input.RequestId,
            RequestHash = hash, Brand = brand!, Model = model!, ModelYear = input.ModelYear,
            FuelType = fuel!, Plate = plate, Engine = engine, Transmission = transmission,
            CreatedAt = clock.GetUtcNow().UtcDateTime,
            Purchase = new PurchaseRecord
            {
                Id = Guid.CreateVersion7(), PurchasedOn = input.PurchasedOn,
                Price = input.PriceCents / 100m, Odometer = input.Odometer
            }
        };
        db.Vehicles.Add(vehicle);
        try
        {
            await db.SaveChangesAsync(ct);
            return new(View(vehicle), null, true);
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            db.ChangeTracker.Clear();
            return await ExistingAsync();
        }
    }
}
