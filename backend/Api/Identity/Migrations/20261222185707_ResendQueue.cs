using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace AutoCompass.Identity.Migrations;

[DbContext(typeof(IdentityDbContext))]
[Migration("20261222185707_ResendQueue")]
public sealed class ResendQueue : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder) =>
        migrationBuilder.Sql("""
            CREATE TABLE "ResendRequests" (
                "Id" uuid PRIMARY KEY,
                "Payload" text NOT NULL,
                "ExpiresAt" timestamptz NOT NULL
            )
            """);

    protected override void Down(MigrationBuilder migrationBuilder) =>
        migrationBuilder.DropTable("ResendRequests");
}
