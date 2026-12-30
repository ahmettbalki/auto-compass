using AutoCompass;
using AutoCompass.Identity;
using AutoCompass.Garage;
using AutoCompass.Transactions;

var builder = WebApplication.CreateBuilder(args);
builder.AddAccountServices();
builder.AddGarageServices();
builder.AddTransactionsServices();
await using var app = builder.Build();
app.MapReadiness();
app.UseGarage();
app.UseTransactions();
AutoCompass.Reports.ReportsModule.MapHistory(app);
app.UseAccounts();
await app.RunAsync();
