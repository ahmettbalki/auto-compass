using AutoCompass.Garage;
using AutoCompass.Transactions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Xunit;

[Collection("Refueling database")]
[Trait("Category", "Integration")]
public sealed class ExpensePersistenceTests(RefuelingFixture fixture)
{
    [Fact]
    public async Task UpgradePreservesExistingFuelPayment()
    {
        await using var source = fixture.Open();
        var connection = new Npgsql.NpgsqlConnectionStringBuilder(source.Database.GetConnectionString())
            { Database = "expense_upgrade" };
        await using var db = new TransactionsDbContext(new DbContextOptionsBuilder<TransactionsDbContext>()
            .UseNpgsql(connection.ConnectionString).Options);
        await db.GetService<IMigrator>().MigrateAsync("20261227220429_InitialTransactions");
        var id = Guid.CreateVersion7();
        var key = Guid.CreateVersion7();
        var owner = fixture.ExistingOwner;
        var vehicle = fixture.ExistingVehicle;
        var day = new DateOnly(2026, 12, 10);
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "TransactionDrafts" ("Id","AccountId","DraftId") VALUES ({key},{owner},{key})""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Payments" ("Id","TransactionDraftId","VehicleId","Date","Amount") VALUES ({id},{key},{vehicle},{day},1250)""");
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"""INSERT INTO "Refuelings" ("PaymentId","FuelType","Liters","StationKey","Tank") VALUES ({id},'Benzin',25,'','unknown')""");
        await db.Database.MigrateAsync();
        Assert.Empty(await db.Expenses.ToListAsync());
        var payment = Assert.Single(await db.Payments.Include(x => x.Refueling).ToListAsync());
        Assert.Equal(id, payment.Id);
        Assert.Equal(1250m, payment.Amount);
        Assert.Equal(25m, payment.Refueling!.Liters);
    }

    [Fact]
    public async Task EveryExpenseCategorySurvivesReopening()
    {
        var owner = Guid.CreateVersion7();
        var car = await fixture.Vehicle(owner);
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, new GarageClock());
        string[] categories = ["maintenance", "repair", "tires", "insurance", "tax", "inspection", "parking", "toll"];
        var expected = new Dictionary<Guid, ExpenseInput>();
        await using (var db = fixture.Open())
        {
            var service = new ExpenseService(db, reader, new GarageClock(), fixture.Protection);
            foreach (var category in categories)
            {
                var input = new ExpenseInput(Guid.CreateVersion7(), new(2026, 12, 10), category, 240000);
                var result = await service.SaveAsync(owner, car, new(input), default);
                Assert.True(result.Created);
                expected.Add(result.Saved!.Id, input);
            }
        }

        await using var reopened = fixture.Open();
        var read = new ExpenseService(reopened, reader, new GarageClock(), fixture.Protection);
        var rows = (await read.ListAsync(owner, car, default))!.Items;
        Assert.Equal(categories.Length, rows.Count);
        foreach (var (id, input) in expected)
        {
            Assert.Equal(input, Assert.Single(rows, row => row.Id == id).Input);
            Assert.Equal(input, (await read.FindAsync(owner, car, id, default))!.Input);
        }
    }

    [Fact]
    public async Task OnlyConfirmedExpensesPersistAndReopenSeparately()
    {
        var owner = Guid.CreateVersion7();
        var car = await fixture.Vehicle(owner);
        await using var garage = fixture.Garage();
        var reader = new GarageService(garage, new GarageClock());
        var input = new ExpenseInput(Guid.CreateVersion7(), new(2026, 12, 10), "maintenance", 240000);
        var extra = input with { DraftId = Guid.CreateVersion7(), Date = input.Date.AddDays(1),
            AmountCents = 125050, Business = new string('İ', 120), Description = new string('ğ', 500) };
        await using (var db = fixture.Open())
        {
            var service = new ExpenseService(db, reader, new GarageClock(), fixture.Protection);
            Assert.NotNull((await service.PreviewAsync(owner, car, input, default)).Preview);
            Assert.Empty((await service.ListAsync(owner, car, default))!.Items);
            Assert.True((await service.SaveAsync(owner, car, new(input), default)).Created);
            Assert.Single(await db.Payments.Where(p => p.VehicleId == car).ToListAsync());
            Assert.True((await service.SaveAsync(owner, car, new(extra), default)).Created);
            var fuel = new RefuelingService(db, reader, new GarageClock(), fixture.Protection);
            var fill = new RefuelingInput(Guid.CreateVersion7(), input.Date, "Benzin", 1000, 240000);
            Assert.True((await fuel.SaveAsync(owner, car, new(fill), default)).Created);
        }
        await using var reopened = fixture.Open();
        var expenses = new ExpenseService(reopened, reader, new GarageClock(), fixture.Protection);
        var fills = new RefuelingService(reopened, reader, new GarageClock(), fixture.Protection);
        var rows = (await expenses.ListAsync(owner, car, default))!.Items;
        Assert.Equal(new[] { extra, input }, rows.Select(x => x.Input));
        var fillRow = Assert.Single((await fills.ListAsync(owner, car, default))!.Items);
        Assert.Null(await expenses.FindAsync(owner, car, fillRow.Id, default));
        Assert.Null(await fills.FindAsync(owner, car, rows[0].Id, default));
    }

    [Fact]
    public async Task FailedExpenseLeavesNoDraftOrPayment()
    {
        var owner = Guid.CreateVersion7();
        var car = await fixture.Vehicle(owner);
        await using var db = fixture.Open();
        await using var garage = fixture.Garage();
        var service = new ExpenseService(db, new GarageService(garage, new GarageClock()), new GarageClock(), fixture.Protection);
        var input = new ExpenseInput(Guid.CreateVersion7(), new(2026, 12, 10), "tax", 1, "FailTest");
        var count = await db.Expenses.CountAsync();
        await db.Database.ExecuteSqlRawAsync("""
            ALTER TABLE "Expenses" ADD CONSTRAINT fail_expense CHECK ("Business" <> 'FailTest')
            """);
        try
        {
            var error = await Assert.ThrowsAsync<DbUpdateException>(() => service.SaveAsync(owner, car, new(input), default));
            Assert.Equal("fail_expense", Assert.IsType<Npgsql.PostgresException>(error.InnerException).ConstraintName);
            await using var check = fixture.Open();
            Assert.False(await check.Drafts.AnyAsync(x => x.AccountId == owner));
            Assert.False(await check.Payments.AnyAsync(x => x.VehicleId == car));
            Assert.Equal(count, await check.Expenses.CountAsync());
        }
        finally
        {
            await db.Database.ExecuteSqlRawAsync("""ALTER TABLE "Expenses" DROP CONSTRAINT fail_expense""");
        }
    }
}
