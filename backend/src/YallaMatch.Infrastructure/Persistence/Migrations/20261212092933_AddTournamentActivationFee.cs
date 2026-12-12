using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace YallaMatch.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AddTournamentActivationFee : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<decimal>(
                name: "ActivationFeeAmount",
                table: "FriendlyTournaments",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: false,
                defaultValue: 0m);

            migrationBuilder.AddColumn<int>(
                name: "ActivationPaymentStatus",
                table: "FriendlyTournaments",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<string>(
                name: "ActivationRejectionReason",
                table: "FriendlyTournaments",
                type: "nvarchar(240)",
                maxLength: 240,
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "ActivationReviewedAtUtc",
                table: "FriendlyTournaments",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "ActivationScreenshotPath",
                table: "FriendlyTournaments",
                type: "nvarchar(max)",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "ActivationUploadedAtUtc",
                table: "FriendlyTournaments",
                type: "datetimeoffset",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "ActivationFeeAmount",
                table: "FriendlyTournaments");

            migrationBuilder.DropColumn(
                name: "ActivationPaymentStatus",
                table: "FriendlyTournaments");

            migrationBuilder.DropColumn(
                name: "ActivationRejectionReason",
                table: "FriendlyTournaments");

            migrationBuilder.DropColumn(
                name: "ActivationReviewedAtUtc",
                table: "FriendlyTournaments");

            migrationBuilder.DropColumn(
                name: "ActivationScreenshotPath",
                table: "FriendlyTournaments");

            migrationBuilder.DropColumn(
                name: "ActivationUploadedAtUtc",
                table: "FriendlyTournaments");
        }
    }
}
