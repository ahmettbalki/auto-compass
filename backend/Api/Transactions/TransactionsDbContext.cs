using Microsoft.EntityFrameworkCore;

namespace AutoCompass.Transactions;

public sealed class TransactionsDbContext(DbContextOptions<TransactionsDbContext> options) : DbContext(options)
{
    public DbSet<TransactionDraft> Drafts => Set<TransactionDraft>();
    public DbSet<PaymentChange> Changes => Set<PaymentChange>();
    public DbSet<Expense> Expenses => Set<Expense>();
    public DbSet<Payment> Payments => Set<Payment>();
    public DbSet<Refueling> Refuelings => Set<Refueling>();

    protected override void OnModelCreating(ModelBuilder builder)
    {
        builder.Entity<TransactionDraft>(entity =>
        {
            entity.ToTable("TransactionDrafts");
            entity.HasIndex(x => new { x.AccountId, x.DraftId }).IsUnique();
            entity.HasOne(x => x.Payment).WithOne(x => x.Draft)
                .HasForeignKey<Payment>(x => x.TransactionDraftId);
        });
        builder.Entity<PaymentChange>(entity =>
        {
            entity.ToTable("PaymentChanges");
            entity.HasKey(x => new { x.AccountId, x.RequestId });
            entity.HasIndex(x => new { x.AccountId, x.VehicleId, x.PaymentId });
            entity.Property(x => x.Fingerprint).HasMaxLength(64);
        });
        builder.Entity<Payment>(entity =>
        {
            entity.ToTable("Payments");
            entity.Property(x => x.Version).HasDefaultValue(1L).IsConcurrencyToken();
            entity.Property(x => x.Sequence).UseIdentityAlwaysColumn();
            entity.Property(x => x.Amount).HasPrecision(18, 2);
            entity.HasIndex(x => new { x.VehicleId, x.Date, x.Odometer });
            entity.HasOne(x => x.Refueling).WithOne().HasForeignKey<Refueling>(x => x.PaymentId);
        });
        builder.Entity<Expense>(entity =>
        {
            entity.ToTable("Expenses");
            entity.HasKey(x => x.PaymentId);
            entity.HasOne<Payment>().WithOne(x => x.Expense).HasForeignKey<Expense>(x => x.PaymentId);
            entity.Property(x => x.Category).HasMaxLength(16);
        });
        builder.Entity<Refueling>(entity =>
        {
            entity.ToTable("Refuelings");
            entity.HasKey(x => x.PaymentId);
            entity.Property(x => x.Liters).HasPrecision(12, 3);
            entity.Property(x => x.UnitPrice).HasPrecision(12, 4);
            entity.Property(x => x.FuelType).HasMaxLength(40);
            entity.Property(x => x.Station).HasMaxLength(120);
            entity.Property(x => x.MissingBefore).HasDefaultValue(false);
            entity.Property(x => x.Tank).HasMaxLength(7);
        });
    }
}
