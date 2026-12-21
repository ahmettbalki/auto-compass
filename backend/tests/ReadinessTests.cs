using AutoCompass;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Xunit;

public class ReadinessTests
{
    [Fact]
    public async Task ReadsOnlyConstant()
    {
        Assert.Equal("SELECT 1", Readiness.Query);
        var reads = 0;
        Task<object?> Read(CancellationToken _) => Task.FromResult<object?>(++reads);
        Assert.Equal(200, Assert.IsAssignableFrom<IStatusCodeHttpResult>(
            await Readiness.CheckAsync(Read, default)).StatusCode);
        Assert.IsType<ProblemHttpResult>(await Readiness.CheckAsync(Read, default));
        Assert.Equal(2, reads);
    }

    [Fact]
    public async Task HidesFailures()
    {
        var result = await Readiness.CheckAsync(
            _ => throw new TimeoutException("secret-host"), default);
        var error = Assert.IsType<ProblemHttpResult>(result);
        Assert.Equal(503, error.StatusCode);
        Assert.Equal("unavailable", error.ProblemDetails.Extensions["code"]);
        Assert.DoesNotContain("secret-host", System.Text.Json.JsonSerializer.Serialize(error.ProblemDetails));
    }
}
