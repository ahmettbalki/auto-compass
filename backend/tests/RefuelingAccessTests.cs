using AutoCompass.Garage;
using Xunit;

[Collection("Garage database")]
[Trait("Category", "Integration")]
public sealed class RefuelingAccessTests(GarageFixture fixture)
{
    [Fact]
    public async Task OnlyOwnerCanReadPurchase()
    {
        await using var db = fixture.Open();
        var owner = Guid.NewGuid();
        var service = new GarageService(db, new GarageClock());
        var request = GarageExample.Request();
        var id = (await service.CreateAsync(owner, request, default)).Vehicle!.Id;
        IVehiclePurchaseReader reader = service;
        Assert.Equal(new VehiclePurchase(request.PurchasedOn, request.Odometer),
            await reader.ReadAsync(owner, id, default));
        Assert.Null(await reader.ReadAsync(Guid.NewGuid(), id, default));
        Assert.Null(await reader.ReadAsync(owner, Guid.NewGuid(), default));
    }
}
