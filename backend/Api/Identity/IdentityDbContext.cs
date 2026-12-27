using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Identity;

public sealed class IdentityDbContext(DbContextOptions<IdentityDbContext> options)
    : IdentityDbContext<Account, IdentityRole<Guid>, Guid>(options)
{
    public DbSet<DeviceSession> DeviceSessions => Set<DeviceSession>();
    public DbSet<EmailChallenge> EmailChallenges => Set<EmailChallenge>();

    protected override void OnModelCreating(ModelBuilder builder)
    {
        base.OnModelCreating(builder);
        builder.Entity<Account>(entity =>
        {
            entity.ToTable("Accounts");
            entity.Property(x => x.Id).HasColumnType("uuid");
            entity.Property(x => x.CreatedAt).HasColumnType("timestamp with time zone");
            entity.Property(x => x.LastActivityAt).HasColumnType("timestamp with time zone");
            entity.Property(x => x.LoginBlockedUntil).HasColumnType("timestamp with time zone");
            entity.HasIndex(x => x.NormalizedEmail).IsUnique().HasDatabaseName("UX_Accounts_NormalizedEmail");
        });
        builder.Entity<DeviceSession>(entity =>
        {
            entity.ToTable("DeviceSessions");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.RefreshTokenHash).HasMaxLength(32).IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => x.RefreshTokenHash).IsUnique();
            entity.HasIndex(x => new { x.AccountId, x.RevokedAt });
            entity.HasOne(x => x.Account).WithMany(x => x.DeviceSessions)
                .HasForeignKey(x => x.AccountId).OnDelete(DeleteBehavior.Cascade);
        });
        builder.Entity<EmailChallenge>(entity =>
        {
            entity.ToTable("EmailChallenges");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.TokenHash).HasMaxLength(32).IsRequired();
            entity.Property(x => x.DeliveredAt).HasColumnType("timestamp with time zone");
            entity.Property(x => x.ProtectedDeliveryPayload);
            entity.Property(x => x.NextDeliveryAt).HasColumnType("timestamp with time zone");
            entity.HasIndex(x => x.TokenHash).IsUnique();
            entity.HasIndex(x => new { x.AccountId, x.ExpiresAt });
            entity.HasOne(x => x.Account).WithMany(x => x.EmailChallenges)
                .HasForeignKey(x => x.AccountId).OnDelete(DeleteBehavior.Cascade);
        });
    }
}
