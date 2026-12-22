using System.Text.RegularExpressions;

namespace AutoCompass.Identity;

public static partial class AccountErrors
{
    [GeneratedRegex(@"\A[^\s@]+@[^\s@]+\.[^\s@]+\z", RegexOptions.NonBacktracking)]
    private static partial Regex Address();

    public static bool ValidRegistration(string? email, string? password) =>
        email?.Trim() is { Length: > 0 and <= 256 } address && Address().IsMatch(address) &&
        password is { Length: <= 256 } && password.EnumerateRunes().Count() is >= 15 and <= 128;

    public static IResult InvalidRegistration() => Results.Problem(statusCode: 400,
        title: "Geçerli bir e-posta ve 15–128 karakterlik parola girin.",
        extensions: new Dictionary<string, object?> { ["code"] = "registration_invalid" });
}
