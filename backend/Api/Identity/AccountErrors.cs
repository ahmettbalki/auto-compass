using System.Diagnostics.CodeAnalysis;
using System.Text;
using System.Text.RegularExpressions;

namespace AutoCompass.Identity;

public static partial class AccountErrors
{
    private const string Atom = @"[\p{L}\p{M}\p{Nd}!#$%&'*+/=?^_`{|}~-]+";
    private const string Label = @"[\p{L}\p{Nd}](?:[\p{L}\p{M}\p{Nd}-]*[\p{L}\p{M}\p{Nd}])?";

    [GeneratedRegex(@"\A" + Atom + @"(?:\." + Atom + ")*@" + Label + @"(?:\." + Label + @")+\z",
        RegexOptions.NonBacktracking)]
    private static partial Regex Address();

    public static bool ValidEmail([NotNullWhen(true)] string? email)
    {
        if (email is not { Length: > 0 and <= 256 }) return false;
        var address = email.Trim();
        if (!Address().IsMatch(address)) return false;
        var domain = address[(address.IndexOf('@') + 1)..];
        return domain.Split('.').All(label => label.Length <= 63);
    }

    public static bool ValidPassword([NotNullWhen(true)] string? password, int minimum = 1) =>
        password is { Length: <= 256 } && password.EnumerateRunes().Count() is var count &&
        count >= minimum && count <= 128;

    public static bool ValidChallenge([NotNullWhen(true)] string? token) =>
        token is { Length: 43 } && token.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_');

    public static bool ValidSessionToken([NotNullWhen(true)] string? value) =>
        value is { Length: > 0 and <= 2048 };

    public static bool ValidRegistration(string? email, string? password)
    {
        if (!ValidEmail(email) || !ValidPassword(password, 15)) return false;
        var address = email.AsSpan().Trim();
        return Encoding.UTF8.GetByteCount(address[..address.IndexOf('@')]) <= 64 &&
            Encoding.UTF8.GetByteCount(address) <= 254;
    }

    public static IResult InvalidInput() => Results.Problem(statusCode: 400,
        title: "İstek geçersiz.",
        extensions: new Dictionary<string, object?> { ["code"] = "invalid_request" });

    public static IResult InvalidRegistration() => Results.Problem(statusCode: 400,
        title: "Geçerli bir e-posta ve 15–128 karakterlik parola girin.",
        extensions: new Dictionary<string, object?> { ["code"] = "registration_invalid" });
}
