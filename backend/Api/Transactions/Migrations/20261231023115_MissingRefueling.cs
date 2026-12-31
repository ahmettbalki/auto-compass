using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Api.Transactions.Migrations
{
    /// <inheritdoc />
    public partial class MissingRefueling : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "MissingBefore",
                table: "Refuelings",
                type: "boolean",
                nullable: false,
                defaultValue: false);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "MissingBefore",
                table: "Refuelings");
        }
    }
}
