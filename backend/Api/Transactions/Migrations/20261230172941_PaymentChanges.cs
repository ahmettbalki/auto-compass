using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Api.Transactions.Migrations
{
    /// <inheritdoc />
    public partial class PaymentChanges : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<long>(
                name: "Version",
                table: "Payments",
                type: "bigint",
                nullable: false,
                defaultValue: 1L);

            migrationBuilder.CreateTable(
                name: "PaymentChanges",
                columns: table => new
                {
                    AccountId = table.Column<Guid>(type: "uuid", nullable: false),
                    RequestId = table.Column<Guid>(type: "uuid", nullable: false),
                    VehicleId = table.Column<Guid>(type: "uuid", nullable: false),
                    PaymentId = table.Column<Guid>(type: "uuid", nullable: false),
                    Deleted = table.Column<bool>(type: "boolean", nullable: false),
                    Fingerprint = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentChanges", x => new { x.AccountId, x.RequestId });
                });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentChanges_AccountId_VehicleId_PaymentId",
                table: "PaymentChanges",
                columns: new[] { "AccountId", "VehicleId", "PaymentId" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "PaymentChanges");

            migrationBuilder.DropColumn(
                name: "Version",
                table: "Payments");
        }
    }
}
