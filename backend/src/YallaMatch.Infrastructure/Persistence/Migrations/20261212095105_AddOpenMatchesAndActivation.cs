using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace YallaMatch.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AddOpenMatchesAndActivation : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "OpenMatches",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    VenueId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CourtId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    HostCustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    HostSessionId = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(160)", maxLength: 160, nullable: false),
                    SportType = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    Date = table.Column<string>(type: "nvarchar(10)", maxLength: 10, nullable: false),
                    FromHour = table.Column<int>(type: "int", nullable: false),
                    ToHour = table.Column<int>(type: "int", nullable: false),
                    CourtBookingPrice = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    PerPlayerPrice = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    MaxPlayers = table.Column<int>(type: "int", nullable: false),
                    Status = table.Column<int>(type: "int", nullable: false),
                    FillDeadlineUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    FilledAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    CancellationReason = table.Column<string>(type: "nvarchar(240)", maxLength: 240, nullable: true),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_OpenMatches", x => x.Id);
                    table.ForeignKey(
                        name: "FK_OpenMatches_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "OpenMatchPlayers",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OpenMatchId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CustomerSessionId = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    PlayerName = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    PlayerPhone = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    AmountDue = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    PaymentStatus = table.Column<int>(type: "int", nullable: false),
                    ScreenshotPath = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    RejectionReason = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    QrToken = table.Column<string>(type: "nvarchar(450)", nullable: true),
                    TrackingCode = table.Column<string>(type: "nvarchar(40)", maxLength: 40, nullable: true),
                    IsWithdrawn = table.Column<bool>(type: "bit", nullable: false),
                    NotifiedForPaymentAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    JoinedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    UploadedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    ReviewedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_OpenMatchPlayers", x => x.Id);
                    table.ForeignKey(
                        name: "FK_OpenMatchPlayers_Customers_CustomerId",
                        column: x => x.CustomerId,
                        principalTable: "Customers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "FK_OpenMatchPlayers_OpenMatches_OpenMatchId",
                        column: x => x.OpenMatchId,
                        principalTable: "OpenMatches",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatches_CourtId",
                table: "OpenMatches",
                column: "CourtId");

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatches_SportType_Status_Date",
                table: "OpenMatches",
                columns: new[] { "SportType", "Status", "Date" });

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchPlayers_CustomerId",
                table: "OpenMatchPlayers",
                column: "CustomerId");

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchPlayers_CustomerSessionId_JoinedAtUtc",
                table: "OpenMatchPlayers",
                columns: new[] { "CustomerSessionId", "JoinedAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchPlayers_OpenMatchId_IsWithdrawn",
                table: "OpenMatchPlayers",
                columns: new[] { "OpenMatchId", "IsWithdrawn" });

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchPlayers_QrToken",
                table: "OpenMatchPlayers",
                column: "QrToken",
                unique: true,
                filter: "[QrToken] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchPlayers_TrackingCode",
                table: "OpenMatchPlayers",
                column: "TrackingCode",
                unique: true,
                filter: "[TrackingCode] IS NOT NULL");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "OpenMatchPlayers");

            migrationBuilder.DropTable(
                name: "OpenMatches");
        }
    }
}
