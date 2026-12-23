using Microsoft.AspNetCore.Mvc;

namespace AutoCompass.Identity;

public static class AccountEndpoints
{
    // Süreyi hesap sorgusundan önce başlat. Yavaş işlemlerde kalıcı kaydı bekle.
    private static async Task<IResult> AcceptAsync(Func<Task> operation, CancellationToken ct)
    {
        var window = Task.Delay(TimeSpan.FromMilliseconds(1500), ct);
        await operation();
        await window;
        return Results.Accepted();
    }

    public static IEndpointRouteBuilder MapAccountEndpoints(this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/accounts");
        group.MapPost("/register", async (
            RegistrationRequest request,
            RegistrationService service,
            CancellationToken cancellationToken) =>
        {
            if (!AccountErrors.ValidRegistration(request.Email, request.Password))
                return AccountErrors.InvalidRegistration();
            return await AcceptAsync(() => service.RegisterAsync(request.Email, request.Password, cancellationToken), cancellationToken);
        }).AllowAnonymous();
        group.MapPost("/resend-confirmation", async (
            ResendConfirmationRequest request,
            RegistrationService service,
            CancellationToken cancellationToken) =>
        {
            if (!AccountErrors.ValidEmail(request.Email)) return AccountErrors.InvalidInput();
            return await AcceptAsync(() => service.EnqueueResendAsync(request.Email, cancellationToken), cancellationToken);
        }).AllowAnonymous();
        group.MapPost("/login", async (
            LoginRequest request,
            LoginService service,
            CancellationToken cancellationToken) =>
        {
            var result = await service.LoginAsync(request.Email, request.Password, cancellationToken);
            return result.Succeeded
                ? Results.Ok(result.Tokens)
                : Results.Problem(statusCode: StatusCodes.Status401Unauthorized,
                    title: "E-posta veya parola hatalı.",
                    extensions: new Dictionary<string, object?> { ["code"] = "invalid_credentials" });
        }).AllowAnonymous();
        group.MapPost("/refresh", async (
            RefreshRequest request,
            SessionService service,
            CancellationToken cancellationToken) =>
        {
            if (!AccountErrors.ValidSessionToken(request.RefreshToken)) return AccountErrors.InvalidInput();
            var (tokens, inactive) = await service.RotateWithReasonAsync(request.RefreshToken ?? "", cancellationToken);
            return tokens is null ? Results.Problem(statusCode: StatusCodes.Status401Unauthorized,
                title: "Oturum geçersiz veya süresi dolmuş.",
                extensions: new Dictionary<string, object?> { ["code"] = inactive ? "session_inactive" : "session_invalid" })
                : Results.Ok(tokens);
        }).AllowAnonymous();
        group.MapPost("/logout", async (
            LogoutRequest request,
            SessionService service,
            CancellationToken cancellationToken) =>
        {
            if (!AccountErrors.ValidSessionToken(request.RevocationToken)) return AccountErrors.InvalidInput();
            await service.RevokeAsync(request.RevocationToken ?? "", cancellationToken);
            return Results.NoContent();
        }).AllowAnonymous();
        group.MapPost("/confirm-email", async (
            ConfirmationRequest request,
            RegistrationService service,
            CancellationToken cancellationToken) =>
        {
            var confirmed = await service.ConfirmAsync(request.Email, request.Token, cancellationToken);
            return confirmed ? Results.NoContent() : Results.Problem(
                statusCode: StatusCodes.Status400BadRequest,
                title: "Doğrulama bağlantısı geçersiz veya süresi dolmuş.",
                extensions: new Dictionary<string, object?> { ["code"] = "confirmation_invalid" });
        }).AllowAnonymous();
        group.MapGet("/me", (HttpContext context) =>
        {
            var owner = context.User.FindFirst("sub")!.Value;
            return context.Request.Query.Count == 0 ? Results.Ok(new { accountId = owner }) : Results.Forbid();
        }).RequireAuthorization();
        group.MapPost("/activity", async (HttpContext context, SessionService service, CancellationToken ct) =>
            await service.ExtendAsync(Guid.Parse(context.User.FindFirst("sid")!.Value),
                Guid.Parse(context.User.FindFirst("sub")!.Value), ct) is { } receipt
                ? Results.Ok(receipt) : Results.Unauthorized()).RequireAuthorization();
        return endpoints;
    }
}

public sealed record RegistrationRequest(string? Email, string? Password);
public sealed record ConfirmationRequest(string? Email, string? Token);
public sealed record ResendConfirmationRequest(string? Email);
public sealed record LoginRequest(string? Email, string? Password);
public sealed record RefreshRequest(string? RefreshToken);
public sealed record LogoutRequest(string? RevocationToken);
