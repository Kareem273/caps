using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace YallaMatch.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AddFriendlyTournaments : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "FriendlyTournaments",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    VenueId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CourtId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrganizerCustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    OrganizerSessionId = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(160)", maxLength: 160, nullable: false),
                    SportType = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    Format = table.Column<string>(type: "nvarchar(80)", maxLength: 80, nullable: false),
                    Level = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    MatchDays = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    Date = table.Column<string>(type: "nvarchar(10)", maxLength: 10, nullable: false),
                    FromHour = table.Column<int>(type: "int", nullable: false),
                    ToHour = table.Column<int>(type: "int", nullable: false),
                    CourtBookingPrice = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    TeamShareAmount = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    MaxTeams = table.Column<int>(type: "int", nullable: false),
                    Status = table.Column<int>(type: "int", nullable: false),
                    RegistrationDeadlineUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    PaymentDeadlineUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    CancellationReason = table.Column<string>(type: "nvarchar(240)", maxLength: 240, nullable: true),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_FriendlyTournaments", x => x.Id);
                    table.ForeignKey(
                        name: "FK_FriendlyTournaments_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentTeams",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    TournamentId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CustomerSessionId = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    TeamName = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    CaptainName = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    CaptainPhone = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    AmountDue = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    Status = table.Column<int>(type: "int", nullable: false),
                    PaymentStatus = table.Column<int>(type: "int", nullable: false),
                    ScreenshotPath = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    RejectionReason = table.Column<string>(type: "nvarchar(max)", nullable: true),
                    QrToken = table.Column<string>(type: "nvarchar(450)", nullable: true),
                    TrackingCode = table.Column<string>(type: "nvarchar(40)", maxLength: 40, nullable: true),
                    JoinedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    UploadedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    ReviewedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_TournamentTeams", x => x.Id);
                    table.ForeignKey(
                        name: "FK_TournamentTeams_Customers_CustomerId",
                        column: x => x.CustomerId,
                        principalTable: "Customers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "FK_TournamentTeams_FriendlyTournaments_TournamentId",
                        column: x => x.TournamentId,
                        principalTable: "FriendlyTournaments",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_FriendlyTournaments_CourtId",
                table: "FriendlyTournaments",
                column: "CourtId");

            migrationBuilder.CreateIndex(
                name: "IX_FriendlyTournaments_SportType_Status_Date",
                table: "FriendlyTournaments",
                columns: new[] { "SportType", "Status", "Date" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentTeams_CustomerId",
                table: "TournamentTeams",
                column: "CustomerId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentTeams_CustomerSessionId_JoinedAtUtc",
                table: "TournamentTeams",
                columns: new[] { "CustomerSessionId", "JoinedAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentTeams_QrToken",
                table: "TournamentTeams",
                column: "QrToken",
                unique: true,
                filter: "[QrToken] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentTeams_TournamentId_Status",
                table: "TournamentTeams",
                columns: new[] { "TournamentId", "Status" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentTeams_TrackingCode",
                table: "TournamentTeams",
                column: "TrackingCode",
                unique: true,
                filter: "[TrackingCode] IS NOT NULL");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "TournamentTeams");

            migrationBuilder.DropTable(
                name: "FriendlyTournaments");
        }
    }
}
