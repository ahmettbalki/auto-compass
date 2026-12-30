using ArchUnitNET.Loader;
using ArchUnitNET.xUnit;
using AutoCompass.Identity;
using static ArchUnitNET.Fluent.ArchRuleDefinition;
using Xunit;

public sealed class ArchitectureTests
{
    [Fact]
    public void GarageOnlyExposesItsPurchaseContractToTransactions()
    {
        var architecture = new ArchLoader().LoadAssemblies(typeof(Account).Assembly).Build();
        var garageInternals = Types().That().ResideInNamespaceMatching(@"^AutoCompass\.Garage(\.|$)")
            .And().DoNotHaveFullName(typeof(AutoCompass.Garage.IVehiclePurchaseReader).FullName!)
            .And().DoNotHaveFullName(typeof(AutoCompass.Garage.VehiclePurchase).FullName!);
        Types().That().ResideInNamespaceMatching(@"^AutoCompass\.Transactions(\.|$)")
            .Should().NotDependOnAny(garageInternals).Check(architecture);
        Types().That().ResideInNamespaceMatching(@"^AutoCompass\.Garage(\.|$)")
            .Should().NotDependOnAny(Types().That().ResideInNamespaceMatching(@"^AutoCompass\.Transactions(\.|$)"))
            .Check(architecture);
    }

    [Fact]
    public void ReportsReadOnlyThroughHistoryContracts()
    {
        var architecture = new ArchLoader().LoadAssemblies(typeof(Account).Assembly).Build();
        var reports = Types().That().ResideInNamespaceMatching(@"^AutoCompass\.Reports(\.|$)");
        var internals = Types().That().ResideInNamespaceMatching(@"^AutoCompass\.(Garage|Transactions)(\.|$)")
            .And().DoNotHaveFullName(typeof(AutoCompass.Transactions.ITransactionHistoryReader).FullName!)
            .And().DoNotHaveFullName(typeof(AutoCompass.Transactions.HistorySelection).FullName!)
            .And().DoNotHaveFullName(typeof(AutoCompass.Transactions.HistoryItem).FullName!)
            .And().DoNotHaveFullName(typeof(AutoCompass.Transactions.HistorySnapshot).FullName!)
            .And().DoNotHaveFullName(typeof(AutoCompass.Transactions.InvalidHistoryFilterException).FullName!);
        reports.Should().NotDependOnAny(internals).Check(architecture);
        Types().That().ResideInNamespaceMatching(@"^AutoCompass\.(Garage|Transactions)(\.|$)")
            .Should().NotDependOnAny(reports).Check(architecture);
    }

    [Fact]
    public void OnlyIdentityMayUseItsPersistenceAndDeliveryTypes()
    {
        var architecture = new ArchLoader().LoadAssemblies(typeof(Account).Assembly).Build();
        var internals = Types().That().ResideInNamespaceMatching(@"^AutoCompass\.Identity(\.|$)")
            .And().DoNotHaveFullName(typeof(IdentityModule).FullName!);
        Types().That().DoNotResideInNamespaceMatching(@"^AutoCompass\.Identity(\.|$)")
            .Should().NotDependOnAny(internals).Check(architecture);
    }
}
