using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace YallaMatch.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class UpdateCourtSportTypes : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""
                UPDATE [dbo].[Courts]
                SET [SportType] = CASE LOWER([SportType])
                    WHEN N'soccer' THEN N'Football'
                    WHEN N'basketball' THEN N'Handball'
                    WHEN N'multi' THEN N'Multipurpose'
                    WHEN N'multi-purpose' THEN N'Multipurpose'
                    WHEN N'tabletennis' THEN N'Padel'
                    WHEN N'table tennis' THEN N'Padel'
                    ELSE [SportType]
                END
                WHERE LOWER([SportType]) IN (N'soccer', N'basketball', N'multi', N'multi-purpose', N'tabletennis', N'table tennis');
                """);

            migrationBuilder.AlterColumn<string>(
                name: "SportType",
                table: "Courts",
                type: "nvarchar(32)",
                maxLength: 32,
                nullable: false,
                defaultValue: "Football",
                oldClrType: typeof(string),
                oldType: "nvarchar(32)",
                oldMaxLength: 32,
                oldDefaultValue: "Soccer");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AlterColumn<string>(
                name: "SportType",
                table: "Courts",
                type: "nvarchar(32)",
                maxLength: 32,
                nullable: false,
                defaultValue: "Soccer",
                oldClrType: typeof(string),
                oldType: "nvarchar(32)",
                oldMaxLength: 32,
                oldDefaultValue: "Football");
        }
    }
}
