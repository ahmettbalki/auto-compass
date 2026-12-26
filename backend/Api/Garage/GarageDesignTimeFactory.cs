using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace AutoCompass.Garage;

public sealed class GarageDesignTimeFactory(string? connection) : IDesignTimeDbContextFactory<GarageDbContext>
{
    public GarageDesignTimeFactory() : this(Environment.GetEnvironmentVariable("ConnectionStrings__App")) { }

    public GarageDbContext CreateDbContext(string[] args)
    {
        if (string.IsNullOrWhiteSpace(connection))
            throw new InvalidOperationException("ConnectionStrings__App yapılandırılmalıdır.");
        var options = new DbContextOptionsBuilder<GarageDbContext>().UseNpgsql(connection).Options;
        return new GarageDbContext(options);
    }
}
