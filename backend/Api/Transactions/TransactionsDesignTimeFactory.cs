using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace AutoCompass.Transactions;

public sealed class TransactionsDesignTimeFactory : IDesignTimeDbContextFactory<TransactionsDbContext>
{
    public TransactionsDbContext CreateDbContext(string[] args)
    {
        var connection = Environment.GetEnvironmentVariable("ConnectionStrings__App");
        if (string.IsNullOrWhiteSpace(connection))
            throw new InvalidOperationException("ConnectionStrings__App yapılandırılmalıdır.");
        return new(new DbContextOptionsBuilder<TransactionsDbContext>().UseNpgsql(connection).Options);
    }
}
