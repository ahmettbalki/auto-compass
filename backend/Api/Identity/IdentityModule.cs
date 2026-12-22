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
    public static void AddAccountServices(this WebApplicationBuilder builder)
    {
        builder.Services.AddDataProtection();
        builder.Services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = 429;
            options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(context =>
                context.Request.Path.StartsWithSegments("/api/v1/accounts")
                    ? RateLimitPartition.GetFixedWindowLimiter(context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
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
        app.Use(async (context, next) =>
        {
            if (context.Request.Path.StartsWithSegments("/api/v1/accounts"))
            {
                context.Response.Headers.CacheControl = "no-store";
                if (!context.Request.IsHttps) { context.Response.StatusCode = 404; return; }
            }
            await next();
        });
        app.UseRateLimiter();
        app.UseAuthentication();
        app.UseAuthorization();
        app.MapAccountEndpoints();
        app.MapFallback(() => Results.NotFound()).AllowAnonymous();
    }
}
