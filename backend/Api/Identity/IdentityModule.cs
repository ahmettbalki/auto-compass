using AutoCompass;
using AutoCompass.Identity;
using AutoCompass.Identity.Mail;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using System.Text;

using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.RateLimiting;
using System.Threading.RateLimiting;

namespace AutoCompass.Identity;

public static class IdentityModule
{
    private static string QuotaKey(HttpContext context)
    {
        var lane = context.Request.Path.Value?.TrimEnd('/').ToLowerInvariant() switch
        {
            "/api/v1/accounts/activity" => "activity",
            "/api/v1/accounts/logout" => "logout",
            _ => "account"
        };
        return $"{lane}:{context.Connection.RemoteIpAddress}";
    }

    public static void AddAccountServices(this WebApplicationBuilder builder)
    {
        builder.Services.AddDataProtection();
        builder.Services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = 429;
            options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(context =>
                context.Request.Path.StartsWithSegments("/api/v1/accounts")
                    ? RateLimitPartition.GetFixedWindowLimiter(QuotaKey(context),
                        _ => new FixedWindowRateLimiterOptions { PermitLimit = 40, Window = TimeSpan.FromMinutes(1) })
                    : RateLimitPartition.GetNoLimiter("public"));
        });
        builder.Services.AddAuthorization(options =>
            options.FallbackPolicy = new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build());
        var connection = builder.Configuration.GetConnectionString("App");
        builder.Services.AddDbContext<IdentityDbContext>(options => options.UseNpgsql(connection));
        builder.Services.AddIdentityCore<Account>(options =>
        {
            options.User.RequireUniqueEmail = true;
            options.User.AllowedUserNameCharacters = "";
            options.Password.RequiredLength = 15;
            options.Password.RequiredUniqueChars = 1;
            options.Password.RequireDigit = false;
            options.Password.RequireLowercase = false;
            options.Password.RequireUppercase = false;
            options.Password.RequireNonAlphanumeric = false;
        })
            .AddEntityFrameworkStores<IdentityDbContext>()
            .AddDefaultTokenProviders();
        builder.Services.Configure<AutoCompass.Identity.IdentityOptions>(builder.Configuration.GetSection(AutoCompass.Identity.IdentityOptions.SectionName));
        builder.Services.Configure<VerificationDeliveryOptions>(builder.Configuration.GetSection("VerificationDelivery"));
        builder.Services.AddSingleton(TimeProvider.System);
        builder.Services.AddHttpClient<IVerificationSender, HttpsVerificationSender>();
        builder.Services.AddScoped(provider => ActivatorUtilities.CreateInstance<RegistrationService>(provider, true));
        builder.Services.AddScoped<LoginService>();
        builder.Services.AddScoped<SessionService>();
        builder.Services.AddSingleton<TokenService>();
        builder.Services.Configure<AutoCompass.Identity.TokenOptions>(builder.Configuration.GetSection("Tokens"));
        var tokenConfiguration = builder.Configuration.GetSection("Tokens").Get<AutoCompass.Identity.TokenOptions>() ?? new();
        builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(options =>
            {
                options.MapInboundClaims = false;
                options.IncludeErrorDetails = false;
                options.Events = new JwtBearerEvents
                {
                    OnTokenValidated = async context =>
                    {
                        if (!Guid.TryParse(context.Principal?.FindFirst("sub")?.Value, out var owner) ||
                            !Guid.TryParse(context.Principal?.FindFirst("sid")?.Value, out var session) ||
                            !await context.HttpContext.RequestServices.GetRequiredService<SessionService>()
                                .IsActiveAsync(session, owner, context.HttpContext.RequestAborted))
                            context.Fail("session_invalid");
                    }
                };
                if (tokenConfiguration.SigningKey.Length < 32 ||
                    string.IsNullOrWhiteSpace(tokenConfiguration.Issuer) ||
                    string.IsNullOrWhiteSpace(tokenConfiguration.Audience)) return;
                options.TokenValidationParameters = new TokenValidationParameters
                {
                    ValidateIssuerSigningKey = true,
                    IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(tokenConfiguration.SigningKey)),
                    ValidateIssuer = true,
                    ValidIssuer = tokenConfiguration.Issuer,
                    ValidateAudience = true,
                    ValidAudience = tokenConfiguration.Audience,
                    ValidateLifetime = true,
                    ClockSkew = TimeSpan.Zero
                };
            });

        if (!string.IsNullOrWhiteSpace(connection))
            builder.Services.AddHostedService<VerificationDeliveryWorker>();

    }

    public static void UseAccounts(this WebApplication app)
    {
        app.UseWhen(context => context.Request.Path.StartsWithSegments("/api/v1/accounts"), branch =>
            branch.UseStatusCodePages(async status =>
            {
                var context = status.HttpContext;
                var code = context.Response.StatusCode switch
                {
                    401 => "session_invalid",
                    403 => "forbidden",
                    404 => "not_found",
                    405 => "method_not_allowed",
                    413 => "request_too_large",
                    415 => "unsupported_media_type",
                    429 => "rate_limit",
                    >= 500 => "server_error",
                    _ => "invalid_request"
                };
                await Results.Problem(statusCode: context.Response.StatusCode,
                    title: "İstek tamamlanamadı.",
                    extensions: new Dictionary<string, object?> { ["code"] = code }).ExecuteAsync(context);
            }));
        app.Use(async (context, next) =>
        {
            if (context.Request.Path.StartsWithSegments("/api/v1/accounts"))
            {
                context.Response.Headers.CacheControl = "no-store";
                if (!context.Request.IsHttps) { context.Response.StatusCode = 404; return; }
            }
            try
            {
                await next();
            }
            catch (Exception ex) when (context.Request.Path.StartsWithSegments("/api/v1/accounts") &&
                !context.Response.HasStarted && !context.RequestAborted.IsCancellationRequested)
            {
                context.Response.Clear();
                context.Response.Headers.CacheControl = "no-store";
                context.Response.StatusCode = ex is BadHttpRequestException bad ? bad.StatusCode : 500;
                app.Logger.LogError("Account request failed with {ErrorType}", ex.GetType().Name);
                // Dıştaki durum kodu işleyicisi tek tip güvenli hata gövdesini üretir.
            }
        });
        app.UseRateLimiter();
        app.UseAuthentication();
        app.UseAuthorization();
        app.MapAccountEndpoints();
        app.MapFallback((HttpRequest request) =>
        {
            // JSON dışı isteklerde yönlendirici gövde bekleyen uçları eler.
            if (HttpMethods.IsPost(request.Method) && !request.HasJsonContentType() &&
                request.Path.StartsWithSegments("/api/v1/accounts", out var path) &&
                path.Value?.TrimEnd('/').ToLowerInvariant() is
                    "/register" or "/login" or "/resend-confirmation" or "/confirm-email" or "/logout" or "/refresh")
                return Results.StatusCode(StatusCodes.Status415UnsupportedMediaType);
            return Results.NotFound();
        }).AllowAnonymous();
    }
}
