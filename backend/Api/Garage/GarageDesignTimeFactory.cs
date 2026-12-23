using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace AutoCompass.Garage;

public sealed class GarageDesignTimeFactory : IDesignTimeDbContextFactory<GarageDbContext>
{
    public GarageDbContext CreateDbContext(string[] args)
    {
        var connection = Environment.GetEnvironmentVariable("ConnectionStrings__App")
            ?? "Host=localhost;Database=auto_compass;Username=postgres;Password=postgres";
        var options = new DbContextOptionsBuilder<GarageDbContext>().UseNpgsql(connection).Options;
        return new GarageDbContext(options);
    }
}
