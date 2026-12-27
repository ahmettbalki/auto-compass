using Microsoft.AspNetCore.Identity;

namespace AutoCompass.Identity;

public sealed class Account : IdentityUser<Guid>
{
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? LastActivityAt { get; set; }
    public int FailedLoginCount { get; set; }
    public DateTimeOffset? LoginBlockedUntil { get; set; }
    public ICollection<DeviceSession> DeviceSessions { get; set; } = new List<DeviceSession>();
    public ICollection<EmailChallenge> EmailChallenges { get; set; } = new List<EmailChallenge>();
}
