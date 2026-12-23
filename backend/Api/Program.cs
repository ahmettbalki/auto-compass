using AutoCompass;
using AutoCompass.Identity;

var builder = WebApplication.CreateBuilder(args);
builder.AddAccountServices();
await using var app = builder.Build();
app.MapReadiness();
app.UseAccounts();
await app.RunAsync();
