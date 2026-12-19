using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace YallaMatch.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class UpdateOpenMatchTemplateIndexForPairs : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_OpenMatches_CourtId_Date_TemplateId",
                table: "OpenMatches");

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatches_CourtId_Date_TemplateId_FromHour",
                table: "OpenMatches",
                columns: new[] { "CourtId", "Date", "TemplateId", "FromHour" },
                unique: true,
                filter: "[TemplateId] IS NOT NULL");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_OpenMatches_CourtId_Date_TemplateId_FromHour",
                table: "OpenMatches");

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatches_CourtId_Date_TemplateId",
                table: "OpenMatches",
                columns: new[] { "CourtId", "Date", "TemplateId" },
                unique: true,
                filter: "[TemplateId] IS NOT NULL");
        }
    }
}
