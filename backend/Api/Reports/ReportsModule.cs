using System.Security.Claims;
using AutoCompass.Transactions;

namespace AutoCompass.Reports;

public static class ReportsModule
{
    public static void MapHistory(this WebApplication app)
    {
        app.MapGet("/api/v1/transactions/vehicles/{vehicle:guid}/history", Read)
            .RequireAuthorization().RequireRateLimiting("transactions");
    }

    private static async Task<IResult> Read(Guid vehicle, HttpRequest request, ClaimsPrincipal user,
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
            var snapshot = await reader.ReadAsync(Guid.Parse(user.FindFirstValue("sub")!), vehicle, selection, ct);
            return snapshot is null ? Results.NotFound() : Results.Ok(HistoryReport.Create(vehicle, selection, snapshot));
        }
        catch (InvalidHistoryFilterException) { return Invalid(); }
    }
}
