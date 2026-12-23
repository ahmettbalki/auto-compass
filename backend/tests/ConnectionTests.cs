using System.Diagnostics;
using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using AutoCompass;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Logging;
using Testcontainers.PostgreSql;
using Xunit;

[Trait("Category", "Integration")]
public sealed class ConnectionTests
{
    [Fact]
    public async Task ProductionHasNoProbe()
    {
        using var certificate = CreateCertificate();
        await using var app = CreateApi("Production", certificate, null);
        await app.StartAsync();
        using var client = Connect(app, certificate);
        using var response = await client.GetAsync(Readiness.Path);
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Theory]
    [InlineData("Development", HttpStatusCode.ServiceUnavailable)]
    [InlineData("Test", HttpStatusCode.ServiceUnavailable)]
    [InlineData("Staging", HttpStatusCode.NotFound)]
    public async Task ReadinessIsAvailableOnlyInDevelopmentAndTest(
        string environment, HttpStatusCode expected)
    {
        using var certificate = CreateCertificate();
        await using var app = CreateApi(environment, certificate, null);
        await app.StartAsync();
        using var client = Connect(app, certificate);
        using var response = await client.GetAsync(Readiness.Path);
        Assert.Equal(expected, response.StatusCode);
    }

    [Fact]
    public async Task EmptyDatabaseReachesFlutter()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(RandomNumberGenerator.GetBytes(24))).Build();
        using var deadline = new CancellationTokenSource(TimeSpan.FromMinutes(6));
        var token = deadline.Token;
        await database.StartAsync(token);
        using var certificate = CreateCertificate();
        await using var app = CreateApi("Test", certificate, database.GetConnectionString());
        await app.StartAsync(token);
        using var client = Connect(app, certificate);
        using var healthy = await client.GetAsync(Readiness.Path, token);
        Assert.Equal(HttpStatusCode.OK, healthy.StatusCode);
        Assert.True(healthy.Headers.CacheControl?.NoStore);
        await RunFlutter(client.BaseAddress!, certificate, true, token);

        await database.StopAsync(token);
        using var failed = await client.GetAsync(Readiness.Path, token);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, failed.StatusCode);
        Assert.Equal("application/problem+json", failed.Content.Headers.ContentType?.MediaType);
        Assert.DoesNotContain("Host=", await failed.Content.ReadAsStringAsync(token));
        await RunFlutter(client.BaseAddress!, certificate, false, token);
    }

    private static WebApplication CreateApi(string environment, X509Certificate2 cert, string? database)
    {
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = environment });
        builder.Logging.ClearProviders();
        builder.Configuration["ConnectionStrings:Probe"] = database;
        builder.WebHost.ConfigureKestrel(options =>
            options.Listen(IPAddress.Loopback, 0, endpoint => endpoint.UseHttps(cert)));
        var app = builder.Build();
        app.MapReadiness();
        return app;
    }

    private static X509Certificate2 CreateCertificate()
    {
        using var key = RSA.Create(2048);
        var request = new CertificateRequest("CN=localhost", key, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        var names = new SubjectAlternativeNameBuilder();
        names.AddIpAddress(IPAddress.Loopback);
        names.AddDnsName("localhost");
        request.CertificateExtensions.Add(names.Build());
        using var issued = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddMinutes(-1), DateTimeOffset.UtcNow.AddHours(1));
        // Schannel needs a key container. DefaultKeySet releases it on disposal.
        var bundle = issued.Export(X509ContentType.Pkcs12);
        try
        {
            return X509CertificateLoader.LoadPkcs12(bundle, (string?)null,
                OperatingSystem.IsWindows() ? X509KeyStorageFlags.DefaultKeySet : X509KeyStorageFlags.EphemeralKeySet);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(bundle);
        }
    }

    private static HttpClient Connect(WebApplication app, X509Certificate2 cert) =>
        new(new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, presented, _, _) => cert.Equals(presented)
        }) { BaseAddress = new Uri(app.Urls.Single()) };

    private static async Task RunFlutter(Uri address, X509Certificate2 certificate, bool ready, CancellationToken token)
    {
        var root = Path.GetFullPath("../../../../../", AppContext.BaseDirectory);
        var windows = OperatingSystem.IsWindows();
        var start = new ProcessStartInfo
        {
            WorkingDirectory = Path.Combine(root, "mobile"),
            FileName = windows ? "cmd.exe" : "flutter",
            Arguments = (windows ? "/d /c flutter.bat " : "") +
                "test --no-pub --concurrency=1 -r expanded live_test",
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false
        };
        start.Environment["PROBE_URL"] = new Uri(address, Readiness.Path).AbsoluteUri;
        start.Environment["PROBE_CERT"] = Convert.ToBase64String(System.Text.Encoding.ASCII.GetBytes(certificate.ExportCertificatePem()));
        start.Environment["EXPECT_READY"] = ready ? "yes" : "no";
        using var process = Process.Start(start)!;
        var output = process.StandardOutput.ReadToEndAsync(token);
        var errors = process.StandardError.ReadToEndAsync(token);
        try
        {
            await process.WaitForExitAsync(token);
            var transcript = await output + await errors;
            Assert.True(process.ExitCode == 0 && transcript.Contains("liveConnection"), transcript);
        }
        finally
        {
            if (!process.HasExited)
            {
                process.Kill(entireProcessTree: true);
                await process.WaitForExitAsync(CancellationToken.None);
            }
        }
    }
}
