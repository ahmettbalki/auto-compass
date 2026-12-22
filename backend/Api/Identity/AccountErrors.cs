using System.Diagnostics.CodeAnalysis;
using System.Text.RegularExpressions;

namespace AutoCompass.Identity;

public static partial class AccountErrors
{
    [GeneratedRegex(@"\A[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+\z", RegexOptions.NonBacktracking)]
    private static partial Regex Address();

    public static bool ValidEmail([NotNullWhen(true)] string? email) =>
        email is { Length: > 0 and <= 256 } && Address().IsMatch(email.Trim());

    public static bool ValidPassword([NotNullWhen(true)] string? password, int minimum = 1) =>
        password is { Length: <= 256 } && password.EnumerateRunes().Count() is var count &&
        count >= minimum && count <= 128;

    public static bool ValidChallenge([NotNullWhen(true)] string? token) =>
        token is { Length: 43 } && token.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_');

    public static bool ValidSessionToken([NotNullWhen(true)] string? value) =>
        value is { Length: > 0 and <= 2048 };

    public static bool ValidRegistration(string? email, string? password) =>
        ValidEmail(email) && ValidPassword(password, 15);

    public static IResult InvalidInput() => Results.Problem(statusCode: 400,
        title: "İstek geçersiz.",
        extensions: new Dictionary<string, object?> { ["code"] = "invalid_request" });

    public static IResult InvalidRegistration() => Results.Problem(statusCode: 400,
        title: "Geçerli bir e-posta ve 15–128 karakterlik parola girin.",
        extensions: new Dictionary<string, object?> { ["code"] = "registration_invalid" });
}
