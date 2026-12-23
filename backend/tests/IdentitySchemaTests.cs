using AutoCompass.Identity;
using Microsoft.EntityFrameworkCore;
using Testcontainers.PostgreSql;
using Xunit;

[Trait("Category", "Integration")]
public sealed class IdentitySchemaTests
{
    [Fact]
    public async Task InitialMigrationCreatesAccountSessionAndChallengeSchema()
    {
        await using var database = new PostgreSqlBuilder("postgres:18")
            .WithPassword(Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(24)))
            .Build();
        await database.StartAsync();
        var options = new DbContextOptionsBuilder<IdentityDbContext>()
            .UseNpgsql(database.GetConnectionString())
            .Options;

        await using var context = new IdentityDbContext(options);
        await context.Database.MigrateAsync();

        var tables = await context.Database.SqlQueryRaw<string>(
            "SELECT table_name AS \"Value\" FROM information_schema.tables WHERE table_schema = 'public'")
            .ToListAsync();
        Assert.Contains("Accounts", tables);
        Assert.Contains("DeviceSessions", tables);
        Assert.Contains("EmailChallenges", tables);
        var indexes = await context.Database.SqlQueryRaw<string>(
            "SELECT indexname AS \"Value\" FROM pg_indexes WHERE schemaname = 'public'")
            .ToListAsync();
        Assert.Contains("UX_Accounts_NormalizedEmail", indexes);
    }
}
