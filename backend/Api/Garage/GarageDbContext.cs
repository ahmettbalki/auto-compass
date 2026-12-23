using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Garage;

public sealed class GarageDbContext(DbContextOptions<GarageDbContext> options) : DbContext(options)
{
    public DbSet<VehicleProfile> Vehicles => Set<VehicleProfile>();
    public DbSet<PurchaseRecord> Purchases => Set<PurchaseRecord>();

    protected override void OnModelCreating(ModelBuilder builder)
    {
        builder.Entity<VehicleProfile>(entity =>
        {
            entity.ToTable("Vehicles");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.RequestHash).HasMaxLength(64).IsRequired();
            entity.Property(x => x.Brand).HasMaxLength(100).IsRequired();
            entity.Property(x => x.Model).HasMaxLength(100).IsRequired();
            entity.Property(x => x.FuelType).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Plate).HasMaxLength(20);
            entity.Property(x => x.Engine).HasMaxLength(100);
            entity.Property(x => x.Transmission).HasMaxLength(50);
            entity.Property(x => x.CreatedAt).HasColumnType("timestamp with time zone");
            entity.HasIndex(x => x.AccountId);
            entity.HasIndex(x => new { x.AccountId, x.RequestId }).IsUnique();
        });
        builder.Entity<PurchaseRecord>(entity =>
        {
            entity.ToTable("Purchases");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.PurchasedOn).HasColumnType("date");
            entity.Property(x => x.Price).HasColumnType("numeric(18,2)");
            entity.HasIndex(x => x.VehicleId).IsUnique();
            entity.HasOne(x => x.Vehicle).WithOne(x => x.Purchase)
                .HasForeignKey<PurchaseRecord>(x => x.VehicleId).OnDelete(DeleteBehavior.Cascade);
        });
    }
}
