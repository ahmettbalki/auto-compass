using AutoCompass.Identity;
using AutoCompass.Garage;
using AutoCompass.Identity.Mail;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using System.Diagnostics;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using Testcontainers.PostgreSql;
using Xunit;

[CollectionDefinition("Android", DisableParallelization = true)]
public sealed class AndroidCollection { }

[Collection("Android")]
[Trait("Category", "Integration")]
public sealed class AccountJourneyTests(Xunit.Abstractions.ITestOutputHelper outputHelper)
{
    [Fact]
    public async Task DeviceCanConfirmSignInReopenAndSignOut()
    {
        using var budget = new CancellationTokenSource(TimeSpan.FromMinutes(10));
        var ct = budget.Token;
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24))).Build();
        await database.StartAsync(ct);
        using var cert = AccessTests.Certificate();
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = "Test" });
        builder.Logging.ClearProviders();
        builder.Configuration["ConnectionStrings:App"] = database.GetConnectionString();
        builder.Configuration["Tokens:Issuer"] = "test";
        builder.Configuration["Tokens:Audience"] = "mobile";
        builder.Configuration["Tokens:SigningKey"] = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        builder.WebHost.ConfigureKestrel(o => o.Listen(IPAddress.Loopback, 0, x => x.UseHttps(cert)));
        builder.AddAccountServices();
        builder.AddGarageServices();
        var mailbox = new AccessTests.Mailbox();
        builder.Services.AddSingleton<IVerificationSender>(mailbox);
        await using var app = builder.Build();
        await using var scope = app.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<IdentityDbContext>();
        await db.Database.MigrateAsync(ct);
        await scope.ServiceProvider.GetRequiredService<GarageDbContext>().Database.MigrateAsync(ct);
        app.Use(async (context, next) =>
        {
            if (!HttpMethods.IsPost(context.Request.Method) ||
                context.Request.Path != "/api/v1/accounts/register")
            {
                await next(context);
                return;
            }
            outputHelper.WriteLine("stage: registration received");
            var timer = Stopwatch.StartNew();
            try
            {
                await next(context);
                outputHelper.WriteLine($"stage: registration HTTP {context.Response.StatusCode} after {timer.ElapsedMilliseconds} ms");
            }
            finally
            {
                if (context.RequestAborted.IsCancellationRequested)
                    outputHelper.WriteLine("stage: registration disconnected");
            }
        });
        app.MapGet("/test/mail", async (RegistrationService service, CancellationToken cancellation) =>
        {
            await service.DispatchPendingAsync(cancellation);
            return mailbox.Token is string token ? Results.Text(token) : Results.NotFound();
        }).AllowAnonymous();
        app.UseGarage();
        app.UseAccounts();
        await app.StartAsync(ct);
        var root = Path.GetFullPath("../../../../../", AppContext.BaseDirectory);
        // Windows CreateProcess searches System32 (WSL) before the Git Bash on PATH.
        var bash = OperatingSystem.IsWindows()
            ? (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)
                .Select(directory => Path.Combine(directory.Trim('"'), "bash.exe"))
                .First(path => File.Exists(path) && !path.StartsWith(Environment.SystemDirectory,
                    StringComparison.OrdinalIgnoreCase))
            : "bash";
        var start = new ProcessStartInfo(bash, "scripts/account-emulator")
        {
            WorkingDirectory = root, RedirectStandardOutput = true, RedirectStandardError = true,
            UseShellExecute = false, CreateNoWindow = true
        };
        var home = Directory.CreateTempSubdirectory("account-avd-");
        start.Environment["ANDROID_AVD_HOME"] = home.FullName;
        var avd = "ac_" + Guid.NewGuid().ToString("N");
        start.Environment["ACCOUNT_AVD"] = avd;
        start.Environment["ACCOUNT_PORT"] = new Uri(app.Urls.Single()).Port.ToString();
        start.Environment["ACCOUNT_CERT"] = Convert.ToBase64String(Encoding.ASCII.GetBytes(cert.ExportCertificatePem()));
        try
        {
            using var process = Process.Start(start)!;
            var elapsed = Stopwatch.StartNew();
            var stages = new List<string>();
            var completed = false;
            async Task ReadStagesAsync()
            {
                while (await process.StandardOutput.ReadLineAsync() is { } line)
                {
                    if (line == "accountJourney") completed = true;
                    if (line.StartsWith("stage: ", StringComparison.Ordinal) && line.Length < 70 &&
                        line.All(ch => char.IsAsciiLetterOrDigit(ch) || " :._-".Contains(ch)))
                    {
                        var entry = $"{elapsed.Elapsed.TotalSeconds:F0}s {line}";
                        stages.Add(entry);
                        outputHelper.WriteLine(entry);
                    }
                }
            }
            var output = ReadStagesAsync();
            var errors = process.StandardError.ReadToEndAsync();
            try
            {
                await process.WaitForExitAsync(ct);
                await output;
                await errors;
                Assert.True(process.ExitCode == 0 && stages.LastOrDefault()?.EndsWith("stage: passed", StringComparison.Ordinal) == true && completed,
                    $"Android journey failed ({process.ExitCode}, {string.Join(", ", stages)}).");
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                if (!process.HasExited) process.Kill(entireProcessTree: true);
                await process.WaitForExitAsync();
                await output;
                throw new TimeoutException($"Android journey timed out. {string.Join(", ", stages)}");
            }
            finally
            {
                if (!process.HasExited)
                {
                    process.Kill(entireProcessTree: true);
                    await process.WaitForExitAsync();
                }
            }
            outputHelper.WriteLine($"stage: session checks after {elapsed.Elapsed.TotalSeconds:F0}s");
            Assert.Equal(2, await db.DeviceSessions.CountAsync(ct));
            Assert.False(await db.DeviceSessions.AnyAsync(x => x.RevokedAt == null, ct));
        }
        finally
        {
            File.Delete(Path.Combine(root, "mobile", "build", avd + "_driver.dart"));
            if (home.Parent?.FullName == Path.TrimEndingDirectorySeparator(Path.GetTempPath()) &&
                home.Name.StartsWith("account-avd-", StringComparison.Ordinal))
            {
                // The emulator child can still hold its disk after the shell has exited.
                for (var attempt = 0; ; attempt++)
                {
                    try
                    {
                        Directory.Delete(home.FullName, recursive: true);
                        break;
                    }
                    catch (IOException) when (attempt < 20)
                    {
                        await Task.Delay(TimeSpan.FromSeconds(1));
                    }
                }
            }
        }
    }
}
