namespace AutoCompass.Identity;

public sealed class IdentityOptions
{
    public const string SectionName = "Identity";
    public TimeSpan InactivityLimit { get; init; } = TimeSpan.FromDays(30);
    public TimeSpan EmailChallengeLifetime { get; init; } = TimeSpan.FromHours(24);
    public int PasswordMinimumLength { get; init; } = 15;
    public int PasswordMaximumLength { get; init; } = 128;
    public int FailedLoginLimit { get; init; } = 5;
    public TimeSpan LoginBlockDuration { get; init; } = TimeSpan.FromMinutes(15);
}
