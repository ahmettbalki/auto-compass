namespace AutoCompass.Transactions;

public sealed record ExpenseInput(Guid DraftId, DateOnly Date, string? Category, long AmountCents,
    string? Business = null, long? Odometer = null, string? Description = null);

public sealed record ExpenseConfirmation(ExpenseInput Input, Guid? SeparateFrom = null,
    string? ConfirmationToken = null);
public sealed record ExpenseView(Guid Id, Guid VehicleId, ExpenseInput Input, long Version);
public sealed record ExpensePreview(ExpenseView? Previous, string? ConfirmationToken = null);
public sealed record ExpenseList(DateOnly Today, DateOnly PurchasedOn, long CurrentOdometer,
    IReadOnlyList<ExpenseView> Items);
public sealed record ExpenseResult(string? Error = null, ExpensePreview? Preview = null,
    ExpenseView? Saved = null, bool Created = false);
