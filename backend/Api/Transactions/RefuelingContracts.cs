namespace AutoCompass.Transactions;

// Scales: 1/1000 L, 1/100 TL and 1/10000 TL/L.
public sealed record RefuelingInput(Guid DraftId, DateOnly Date, string? FuelType,
    long Milliliters, long AmountCents, string? Station = null, long? Odometer = null,
    long? UnitPriceTenThousandths = null, string? Tank = null,
    [property: System.Text.Json.Serialization.JsonIgnore(Condition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull)]
    bool? MissingBefore = null);

public sealed record RefuelingConfirmation(RefuelingInput Input, Guid? SeparateFrom = null,
    string? ConfirmationToken = null);

public sealed record RefuelingView(Guid Id, Guid VehicleId, RefuelingInput Input, long Version);

public sealed record RefuelingPreview(string? CalculatedCents, RefuelingView? Previous,
    string? ConfirmationToken = null);

public sealed record RefuelingList(DateOnly Today, DateOnly PurchasedOn, long CurrentOdometer,
    IReadOnlyList<RefuelingView> Items);
