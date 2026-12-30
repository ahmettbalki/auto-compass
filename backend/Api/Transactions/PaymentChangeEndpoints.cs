using System.Security.Claims;

namespace AutoCompass.Transactions;

internal static class PaymentChangeEndpoints
{
    public static void MapPaymentChanges(this WebApplication app)
    {
        var group = app.MapGroup("/api/v1/transactions/vehicles/{vehicle:guid}/payments/{id:guid}")
            .RequireAuthorization().RequireRateLimiting("transactions");
        group.MapPost("/preview", async (Guid vehicle, Guid id, PaymentEdit edit, ClaimsPrincipal user,
            PaymentChangeService service, CancellationToken ct) =>
            Response(await service.PreviewAsync(Owner(user), vehicle, id, edit, ct)));
        group.MapPost("/edit", async (Guid vehicle, Guid id, EditConfirmation confirmation, ClaimsPrincipal user,
            PaymentChangeService service, CancellationToken ct) =>
            Response(await service.EditAsync(Owner(user), vehicle, id, confirmation, ct)));
        group.MapPost("/delete", async (Guid vehicle, Guid id, DeleteConfirmation confirmation, ClaimsPrincipal user,
            PaymentChangeService service, CancellationToken ct) =>
            Response(await service.DeleteAsync(Owner(user), vehicle, id, confirmation, ct)));
    }

    private static Guid Owner(ClaimsPrincipal user) => Guid.Parse(user.FindFirstValue("sub")!);

    internal static async Task<IResult> Missing(PaymentChangeService changes, Guid owner, Guid vehicle,
        Guid id, CancellationToken ct) => await changes.WasDeletedAsync(owner, vehicle, id, ct)
            ? Response(new("deleted")) : Results.NotFound();

    private static IResult Response(PaymentChangeResult result)
    {
        if (result.Error is not { } code) return Results.Ok(result);
        if (code == "not_found") return Results.NotFound();
        var status = code switch
        {
            "version_conflict" or "request_conflict" or "duplicate_changed" => 409,
            "deleted" => 410,
            _ => 400
        };
        var details = new Dictionary<string, object?> { ["code"] = code };
        if (code == "version_conflict") details["current"] = result.Current;
        if (code == "duplicate_changed") details["preview"] = result.Preview;
        return Results.Problem(statusCode: status, title: "İşlem tamamlanamadı.", extensions: details);
    }
}
