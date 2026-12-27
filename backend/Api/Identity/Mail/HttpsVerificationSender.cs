using System.Net.Http.Json;
using Microsoft.Extensions.Options;

namespace AutoCompass.Identity.Mail;

public sealed class VerificationDeliveryOptions
{
    public Uri? Endpoint { get; init; }
    public string? BearerToken { get; init; }
    public Uri? PublicBaseUri { get; init; }
}

public sealed class HttpsVerificationSender(
    HttpClient client,
    IOptions<VerificationDeliveryOptions> options) : IVerificationSender
{
    public async Task SendAsync(string email, string token, CancellationToken cancellationToken)
    {
        var configuration = options.Value;
        if (configuration.Endpoint is null || configuration.Endpoint.Scheme != Uri.UriSchemeHttps ||
            configuration.PublicBaseUri is null || configuration.PublicBaseUri.Scheme != Uri.UriSchemeHttps ||
            string.IsNullOrWhiteSpace(configuration.BearerToken))
            throw new InvalidOperationException("Verification delivery is not configured.");

        using var request = new HttpRequestMessage(HttpMethod.Post, configuration.Endpoint);
        request.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue(
            "Bearer", configuration.BearerToken);
        request.Content = JsonContent.Create(new
        {
            email,
            confirmationUrl = new Uri(configuration.PublicBaseUri,
                $"/account/confirm#email={Uri.EscapeDataString(email)}&token={Uri.EscapeDataString(token)}").AbsoluteUri
        });
        using var response = await client.SendAsync(request, cancellationToken);
        response.EnsureSuccessStatusCode();
    }
}
