using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Garage;

public static class GarageModule
{
    public static void AddGarageServices(this WebApplicationBuilder builder)
    {
        var connection = builder.Configuration.GetConnectionString("App");
        builder.Services.AddDbContext<GarageDbContext>(options => options.UseNpgsql(connection));
        builder.Services.AddScoped<GarageService>();
        builder.Services.AddScoped<IVehiclePurchaseReader>(sp => sp.GetRequiredService<GarageService>());
        builder.Services.AddRateLimiter(options => options.AddPolicy("garage", context =>
            RateLimitPartition.GetFixedWindowLimiter(context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = 40, Window = TimeSpan.FromMinutes(1) })));
    }

    public static void UseGarage(this WebApplication app)
    {
        app.UseWhen(context => context.Request.Path.StartsWithSegments("/api/v1/garage"), branch =>
            branch.UseStatusCodePages(async status =>
            {
                var context = status.HttpContext;
                var code = context.Response.StatusCode switch
                {
                    401 => "session_invalid", 403 => "forbidden", 404 => "not_found",
                    405 => "method_not_allowed", 429 => "rate_limit", >= 500 => "server_error",
                    _ => "invalid_request"
                };
                await Results.Problem(statusCode: context.Response.StatusCode,
                    title: "İstek tamamlanamadı.",
                    extensions: new Dictionary<string, object?> { ["code"] = code }).ExecuteAsync(context);
            }));
        app.Use(async (context, next) =>
        {
            if (context.Request.Path.StartsWithSegments("/api/v1/garage"))
            {
                context.Response.Headers.CacheControl = "no-store";
                if (!context.Request.IsHttps) { context.Response.StatusCode = 404; return; }
            }
            try { await next(); }
            catch (Exception ex) when (context.Request.Path.StartsWithSegments("/api/v1/garage") &&
                !context.Response.HasStarted && !context.RequestAborted.IsCancellationRequested)
            {
                context.Response.Clear();
                context.Response.Headers.CacheControl = "no-store";
                context.Response.StatusCode = ex is BadHttpRequestException bad ? bad.StatusCode : 500;
                app.Logger.LogError("Garage request failed with {ErrorType}", ex.GetType().Name);
            }
        });
        var group = app.MapGroup("/api/v1/garage").RequireAuthorization().RequireRateLimiting("garage");
        group.MapGet("/vehicles", async (ClaimsPrincipal user, GarageService service, CancellationToken ct) =>
            Results.Ok(await service.ListAsync(Owner(user), ct)));
        group.MapGet("/vehicles/{id:guid}", async (Guid id, ClaimsPrincipal user, GarageService service, CancellationToken ct) =>
            await service.FindAsync(Owner(user), id, ct) is { } vehicle
                ? Results.Ok(vehicle) : Results.NotFound());
        group.MapPost("/vehicles", async (CreateVehicleRequest input, ClaimsPrincipal user, GarageService service, CancellationToken ct) =>
        {
            var result = await service.CreateAsync(Owner(user), input, ct);
            if (result.Error is not null)
                return Results.Problem(statusCode: result.Error == "request_conflict" ? 409 : 400,
                    title: "Araç kaydedilemedi.",
                    extensions: new Dictionary<string, object?> { ["code"] = result.Error });
            return result.Created
                ? Results.Created($"/api/v1/garage/vehicles/{result.Vehicle!.Id}", result.Vehicle)
                : Results.Ok(result.Vehicle);
        });
    }

    private static Guid Owner(ClaimsPrincipal user) => Guid.Parse(user.FindFirstValue("sub")!);
}
