using System.Security.Claims;
using AutoCompass.Transactions;

namespace AutoCompass.Reports;

public static class ReportsModule
{
    public static void MapHistory(this WebApplication app)
    {
        app.MapGet("/api/v1/transactions/vehicles/{vehicle:guid}/report", Report)
            .RequireAuthorization().RequireRateLimiting("transactions");
        app.MapGet("/api/v1/transactions/vehicles/{vehicle:guid}/history", History)
            .RequireAuthorization().RequireRateLimiting("transactions");
    }

    private static Task<IResult> History(Guid vehicle, HttpRequest request, ClaimsPrincipal user,
        ITransactionHistoryReader reader, CancellationToken ct) => Read(false, vehicle, request, user, reader, ct);

    private static Task<IResult> Report(Guid vehicle, HttpRequest request, ClaimsPrincipal user,
        ITransactionHistoryReader reader, CancellationToken ct) => Read(true, vehicle, request, user, reader, ct);

    private static async Task<IResult> Read(bool report, Guid vehicle, HttpRequest request, ClaimsPrincipal user,
        ITransactionHistoryReader reader, CancellationToken ct)
    {
        static IResult Invalid() => Results.Problem(statusCode: 400, title: "Dönem veya kategori geçersiz.",
            extensions: new Dictionary<string, object?> { ["code"] = "invalid_filter" });
        var query = request.Query;
        if (query.Any(pair => pair.Key is not ("period" or "category" or "month" or "from" or "to")
            || pair.Value.Count != 1 || pair.Value[0]?.Length > 16)) return Invalid();
        var selection = new HistorySelection(query["period"].FirstOrDefault() ?? "month",
            query["category"].FirstOrDefault() ?? "all", query["month"].FirstOrDefault(),
            query["from"].FirstOrDefault(), query["to"].FirstOrDefault());
        try
        {
            var owner = Guid.Parse(user.FindFirstValue("sub")!);
            if (report)
            {
                var data = await reader.ReadReportAsync(owner, vehicle, selection, ct);
                return data is null ? Results.NotFound() : Results.Ok(VehicleReport.Create(vehicle, selection, data));
            }
            var snapshot = await reader.ReadAsync(owner, vehicle, selection, ct);
            return snapshot is null ? Results.NotFound() : Results.Ok(HistoryReport.Create(vehicle, selection, snapshot));
        }
        catch (InvalidHistoryFilterException) { return Invalid(); }
    }
}
