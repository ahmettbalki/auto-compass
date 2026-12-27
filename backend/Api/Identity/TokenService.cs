using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;

namespace AutoCompass.Identity;

public sealed class TokenOptions
{
    public string Issuer { get; set; } = "";
    public string Audience { get; set; } = "";
    public string SigningKey { get; set; } = "";
    public TimeSpan AccessLifetime { get; set; } = TimeSpan.FromMinutes(10);
}

public sealed class TokenService(IOptions<TokenOptions> options, TimeProvider clock)
{
    public (string AccessToken, DateTimeOffset ExpiresAt) CreateAccessToken(Guid accountId, Guid sessionId)
    {
        var value = options.Value;
        if (value.SigningKey.Length < 32 || string.IsNullOrWhiteSpace(value.Issuer) ||
            string.IsNullOrWhiteSpace(value.Audience))
            throw new InvalidOperationException("Token signing is not configured.");
        var expires = clock.GetUtcNow().Add(value.AccessLifetime);
        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, accountId.ToString()),
            new Claim("sid", sessionId.ToString()),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.CreateVersion7().ToString())
        };
        var credentials = new SigningCredentials(
            new SymmetricSecurityKey(Encoding.UTF8.GetBytes(value.SigningKey)), SecurityAlgorithms.HmacSha256);
        var token = new JwtSecurityToken(value.Issuer, value.Audience, claims,
            notBefore: clock.GetUtcNow().UtcDateTime, expires: expires.UtcDateTime, signingCredentials: credentials);
        return (new JwtSecurityTokenHandler().WriteToken(token), expires);
    }

    public static (string Value, byte[] Hash) CreateRefreshToken()
    {
        var value = Microsoft.AspNetCore.WebUtilities.WebEncoders.Base64UrlEncode(RandomNumberGenerator.GetBytes(32));
        return (value, SHA256.HashData(Encoding.UTF8.GetBytes(value)));
    }

    public static byte[] CreateRefreshTokenHash(string value) => SHA256.HashData(Encoding.UTF8.GetBytes(value));
}
