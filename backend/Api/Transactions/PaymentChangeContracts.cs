namespace AutoCompass.Transactions;

public sealed record PaymentEdit(long Version, ExpenseInput? Expense = null, RefuelingInput? Refueling = null);
public sealed record EditConfirmation(Guid RequestId, PaymentEdit Edit, Guid? SeparateFrom = null,
    string? ConfirmationToken = null);
public sealed record DeleteConfirmation(Guid RequestId, long Version, bool ConfirmDelete);

public sealed record PaymentSnapshot(Guid Id, long Version, ExpenseInput? Expense, RefuelingInput? Refueling);
public sealed record EditPreview(string? CalculatedCents, PaymentSnapshot? Previous, string? ConfirmationToken);
public sealed record PaymentChangeResult(string? Error = null, PaymentSnapshot? Current = null,
    EditPreview? Preview = null, bool Applied = false, bool Replayed = false);
