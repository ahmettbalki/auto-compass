using AutoCompass;
using AutoCompass.Identity;
using AutoCompass.Garage;

var builder = WebApplication.CreateBuilder(args);
builder.AddAccountServices();
builder.AddGarageServices();
await using var app = builder.Build();
app.MapReadiness();
app.UseGarage();
app.UseAccounts();
await app.RunAsync();
