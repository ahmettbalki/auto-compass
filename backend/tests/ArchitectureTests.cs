using ArchUnitNET.Loader;
using ArchUnitNET.xUnit;
using AutoCompass.Identity;
using static ArchUnitNET.Fluent.ArchRuleDefinition;
using Xunit;

public sealed class ArchitectureTests
{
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
