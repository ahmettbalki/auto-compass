using AutoCompass.Identity;
using Xunit;

public sealed class IdentityPolicyTests
{
    [Theory]
    [InlineData(14, false)]
    [InlineData(15, true)]
    [InlineData(128, true)]
    [InlineData(129, false)]
    public void PasswordLengthCountsUnicodeScalars(int length, bool expected)
    {
        var value = string.Concat(Enumerable.Repeat("🚗", length));
        Assert.Equal(expected, AccountErrors.ValidRegistration("owner@example.com", value));
        Assert.False(AccountErrors.ValidRegistration("bad@address", value));
        Assert.False(AccountErrors.ValidRegistration("a b@example.com", value));
    }

    [Fact]
    public void DeviceInactivityLimitIsThirtyDays() =>
        Assert.Equal(TimeSpan.FromDays(30), new IdentityOptions().InactivityLimit);
}
