using System.Security.Claims;

namespace AutoCompass.Transactions;

internal static class RefuelingEndpoints
{
    public static void MapRefuelings(this WebApplication app)
    {
        var group = app.MapGroup("/api/v1/transactions/vehicles/{vehicle:guid}/refuelings")
            .RequireAuthorization().RequireRateLimiting("transactions");
        group.MapGet("", async (Guid vehicle, ClaimsPrincipal user, RefuelingService service, CancellationToken ct) =>
            await service.ListAsync(Owner(user), vehicle, ct) is { } list ? Results.Ok(list) : Results.NotFound());
        group.MapGet("/{id:guid}", async (Guid vehicle, Guid id, ClaimsPrincipal user,
            RefuelingService service, PaymentChangeService changes, CancellationToken ct) =>
            await service.FindAsync(Owner(user), vehicle, id, ct) is { } row ? Results.Ok(row) :
                await PaymentChangeEndpoints.Missing(changes, Owner(user), vehicle, id, ct));
        group.MapPost("/preview", async (Guid vehicle, RefuelingInput input, ClaimsPrincipal user,
            RefuelingService service, CancellationToken ct) =>
            Response(await service.PreviewAsync(Owner(user), vehicle, input, ct)));
        group.MapPost("", async (Guid vehicle, RefuelingConfirmation confirmation, ClaimsPrincipal user,
            RefuelingService service, CancellationToken ct) =>
            Response(await service.SaveAsync(Owner(user), vehicle, confirmation, ct)));
    }

    private static Guid Owner(ClaimsPrincipal user) => Guid.Parse(user.FindFirstValue("sub")!);

    private static IResult Response(RefuelingResult result)
    {
        if (result.Error is { } code)
            return Results.Problem(statusCode: code switch
            {
                "not_found" => 404, "draft_conflict" or "duplicate_changed" => 409, _ => 400
            }, title: "Dolum işlemi tamamlanamadı.", extensions: new Dictionary<string, object?>
            {
                ["code"] = code, ["preview"] = result.Preview
            });
        if (result.Created && result.Saved is { } row)
            return Results.Created($"/api/v1/transactions/vehicles/{row.VehicleId}/refuelings/{row.Id}", result);
        return Results.Ok(result);
    }
}
