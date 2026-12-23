using AutoCompass.Identity;
using Xunit;

public sealed class IdentityPolicyTests
{
    [Fact]
    public void RegistrationLimitsUtf8BytesWithoutBlockingExistingAccounts()
    {
        var domain = new string('d', 63) + "." + new string('b', 63) + "." + new string('c', 61);
        foreach (var local in new[] { new string('a', 64), new string('ü', 32) })
        {
            const string password = "a-long-passphrase-value";
            Assert.True(AccountErrors.ValidRegistration($" {local}@{domain} ", password));
            foreach (var email in new[] { $"{local}a@example.com", $"{local}@{domain}a" })
            {
                Assert.False(AccountErrors.ValidRegistration(email, password));
                Assert.True(AccountErrors.ValidEmail(email));
            }
        }
    }

    [Theory]
    [InlineData("owner@example..com", false)]
    [InlineData("owner@.example.com", false)]
    [InlineData("owner@example.com.", false)]
    [InlineData("first.last@mail.example.com", true)]
    [InlineData("owner@example.com/path", false)]
    [InlineData("owner@exam/ple.com", false)]
    [InlineData("owner@example,com.test", false)]
    [InlineData("owner@-example.com", false)]
    [InlineData("owner@example-.com", false)]
    [InlineData("owner..test@example.com", false)]
    [InlineData(".owner@example.com", false)]
    [InlineData("owner.@example.com", false)]
    [InlineData("owner@exam_ple.com", false)]
    [InlineData("owner@exam ple.com", false)]
    [InlineData("a@b@example.com", false)]
    [InlineData("owner@example.com:443", false)]
    [InlineData("owner@aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.com", false)]
    [InlineData("first.last+tag@my-domain.example.com", true)]
    [InlineData("özgür@örnek.com", true)]
    public void EmailRequiresNonemptyDomainLabels(string address, bool valid)
    {
        Assert.Equal(valid, AccountErrors.ValidEmail(address));
        Assert.Equal(valid, AccountErrors.ValidRegistration(address, "a-long-passphrase-value"));
    }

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
    public void LimitsApplyBeforeLookupOrHashing()
    {
        Assert.True(AccountErrors.ValidPassword("x"));
        Assert.False(AccountErrors.ValidPassword(new string('a', 129)));
        Assert.False(AccountErrors.ValidPassword(string.Concat(Enumerable.Repeat("🚗", 129))));
        Assert.False(AccountErrors.ValidEmail(new string(' ', 256) + "a@b.com"));
        Assert.True(AccountErrors.ValidChallenge(new string('_', 43)));
        Assert.False(AccountErrors.ValidChallenge(new string('a', 44)));
        Assert.False(AccountErrors.ValidChallenge(new string('!', 43)));
        Assert.True(AccountErrors.ValidSessionToken(new string('a', 2048)));
        Assert.False(AccountErrors.ValidSessionToken(new string('a', 2049)));
    }

    [Fact]
    public void DeviceInactivityLimitIsThirtyDays() =>
        Assert.Equal(TimeSpan.FromDays(30), new IdentityOptions().InactivityLimit);
}
