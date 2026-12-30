using System.Threading.RateLimiting;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Transactions;

public static class TransactionsModule
{
    public static void AddTransactionsServices(this WebApplicationBuilder builder)
    {
        var connection = builder.Configuration.GetConnectionString("App");
        builder.Services.AddDbContext<TransactionsDbContext>(options => options.UseNpgsql(connection));
        builder.Services.AddScoped<RefuelingService>();
        builder.Services.AddScoped<ExpenseService>();
        builder.Services.AddScoped<PaymentChangeService>();
        builder.Services.AddScoped<ITransactionHistoryReader, TransactionHistoryReader>();
        builder.Services.AddRateLimiter(options => options.AddPolicy("transactions", context =>
            RateLimitPartition.GetFixedWindowLimiter(context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = 40, Window = TimeSpan.FromMinutes(1) })));
    }

    public static void UseTransactions(this WebApplication app)
    {
        app.UseWhen(context => context.Request.Path.StartsWithSegments("/api/v1/transactions"), branch =>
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
            if (context.Request.Path.StartsWithSegments("/api/v1/transactions"))
            {
                context.Response.Headers.CacheControl = "no-store";
                if (!context.Request.IsHttps) { context.Response.StatusCode = 404; return; }
            }
            try { await next(); }
            catch (Exception ex) when (context.Request.Path.StartsWithSegments("/api/v1/transactions") &&
                !context.Response.HasStarted && !context.RequestAborted.IsCancellationRequested)
            {
                context.Response.Clear();
                context.Response.Headers.CacheControl = "no-store";
                context.Response.StatusCode = ex is BadHttpRequestException bad ? bad.StatusCode : 500;
                app.Logger.LogError("Transactions request failed with {ErrorType}", ex.GetType().Name);
            }
        });
        app.MapRefuelings();
        app.MapExpenses();
        app.MapPaymentChanges();
    }
}
