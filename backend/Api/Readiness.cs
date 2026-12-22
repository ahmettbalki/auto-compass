using System.Data.Common;
using Npgsql;

namespace AutoCompass;

public static class Readiness
{
    public const string Path = "/api/v1/readiness";
    public const string Query = "SELECT 1";

    public static void MapReadiness(this WebApplication app)
    {
        if (!app.Environment.IsDevelopment() && !app.Environment.IsEnvironment("Test"))
            return;

        app.MapGet(Path, async (HttpContext context, CancellationToken cancellation) =>
        {
            context.Response.Headers.CacheControl = "no-store";
            if (!context.Request.IsHttps)
                return Results.NotFound();

            return await CheckAsync(async token =>
            {
                var settings = app.Configuration.GetConnectionString("Probe");
                if (string.IsNullOrWhiteSpace(settings)) return null;
                await using var connection = new NpgsqlConnection(settings);
                await connection.OpenAsync(token);
                await using var command = new NpgsqlCommand(Query, connection);
                return await command.ExecuteScalarAsync(token);
            }, cancellation);
        }).AllowAnonymous();
    }

    public static async Task<IResult> CheckAsync(
        Func<CancellationToken, Task<object?>> read, CancellationToken cancellation)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellation);
        timeout.CancelAfter(TimeSpan.FromSeconds(9));
        try
        {
            if (await read(timeout.Token) is 1 && !timeout.IsCancellationRequested)
                return Results.Ok(new { ready = true });
        }
        catch (Exception error) when (error is DbException or TimeoutException or
            OperationCanceledException or ArgumentException or InvalidOperationException or IOException)
        {
            // A provider error may contain connection details. Return only a stable public error.
        }
        return Results.Problem(statusCode: 503, title: "Bağlantı doğrulanamadı",
            extensions: new Dictionary<string, object?> { ["code"] = "unavailable" });
    }
}
