using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace YallaMatch.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AddFeatures123 : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_OpenMatches_CourtId",
                table: "OpenMatches");

            migrationBuilder.AddColumn<int>(
                name: "AwayScore",
                table: "TournamentMatches",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "HomeScore",
                table: "TournamentMatches",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<bool>(
                name: "IsCompleted",
                table: "TournamentMatches",
                type: "bit",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<string>(
                name: "AssignedTeam",
                table: "OpenMatchPlayers",
                type: "nvarchar(16)",
                maxLength: 16,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<Guid>(
                name: "TemplateId",
                table: "OpenMatches",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<long>(
                name: "Version",
                table: "OpenMatches",
                type: "bigint",
                nullable: false,
                defaultValue: 0L);

            migrationBuilder.AddColumn<bool>(
                name: "IsYallaMatchHosted",
                table: "FriendlyTournaments",
                type: "bit",
                nullable: false,
                defaultValue: false);

            migrationBuilder.CreateTable(
                name: "MatchRecords",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ReservationId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    OpenMatchId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    VenueId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CourtId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Area = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    Date = table.Column<string>(type: "nvarchar(10)", maxLength: 10, nullable: false),
                    FromHour = table.Column<int>(type: "int", nullable: false),
                    ToHour = table.Column<int>(type: "int", nullable: false),
                    RefereeUserId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    Status = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    WinningTeam = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: true),
                    RecordedByUserId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    FinishedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_MatchRecords", x => x.Id);
                    table.ForeignKey(
                        name: "FK_MatchRecords_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "OpenMatchTemplates",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CourtId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    VenueId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    IsEnabled = table.Column<bool>(type: "bit", nullable: false),
                    FromHour = table.Column<int>(type: "int", nullable: false),
                    ToHour = table.Column<int>(type: "int", nullable: false),
                    MaxPlayers = table.Column<int>(type: "int", nullable: false),
                    PerPlayerPrice = table.Column<decimal>(type: "decimal(18,2)", precision: 18, scale: 2, nullable: false),
                    DaysAhead = table.Column<int>(type: "int", nullable: false),
                    DaysOfWeekCsv = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: true),
                    UpdatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_OpenMatchTemplates", x => x.Id);
                    table.ForeignKey(
                        name: "FK_OpenMatchTemplates_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "RefereeProfiles",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    SubjectId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    FullName = table.Column<string>(type: "nvarchar(140)", maxLength: 140, nullable: false),
                    Email = table.Column<string>(type: "nvarchar(180)", maxLength: 180, nullable: false),
                    Area = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    IsActive = table.Column<bool>(type: "bit", nullable: false),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_RefereeProfiles", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "VideoUploadJobs",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    MatchId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    SourceType = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    LocalFilePath = table.Column<string>(type: "nvarchar(400)", maxLength: 400, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(200)", maxLength: 200, nullable: false),
                    StartTimeSeconds = table.Column<int>(type: "int", nullable: true),
                    TrimStartSeconds = table.Column<int>(type: "int", nullable: true),
                    TrimEndSeconds = table.Column<int>(type: "int", nullable: true),
                    Status = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    YoutubeUrl = table.Column<string>(type: "nvarchar(500)", maxLength: 500, nullable: true),
                    ErrorMessage = table.Column<string>(type: "nvarchar(500)", maxLength: 500, nullable: true),
                    UploadedByUserId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    CompletedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_VideoUploadJobs", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "MatchPlayerStats",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    MatchId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    GuestName = table.Column<string>(type: "nvarchar(140)", maxLength: 140, nullable: true),
                    Team = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    Goals = table.Column<int>(type: "int", nullable: false),
                    Assists = table.Column<int>(type: "int", nullable: false),
                    IsWinner = table.Column<bool>(type: "bit", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_MatchPlayerStats", x => x.Id);
                    table.ForeignKey(
                        name: "FK_MatchPlayerStats_MatchRecords_MatchId",
                        column: x => x.MatchId,
                        principalTable: "MatchRecords",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "MatchVideos",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    MatchId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    YoutubeUrl = table.Column<string>(type: "nvarchar(500)", maxLength: 500, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(200)", maxLength: 200, nullable: false),
                    StartTimeSeconds = table.Column<int>(type: "int", nullable: true),
                    AddedByUserId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CreatedAtUtc = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_MatchVideos", x => x.Id);
                    table.ForeignKey(
                        name: "FK_MatchVideos_MatchRecords_MatchId",
                        column: x => x.MatchId,
                        principalTable: "MatchRecords",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatches_CourtId_Date_TemplateId",
                table: "OpenMatches",
                columns: new[] { "CourtId", "Date", "TemplateId" },
                unique: true,
                filter: "[TemplateId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_MatchPlayerStats_CustomerId",
                table: "MatchPlayerStats",
                column: "CustomerId");

            migrationBuilder.CreateIndex(
                name: "IX_MatchPlayerStats_MatchId_CustomerId",
                table: "MatchPlayerStats",
                columns: new[] { "MatchId", "CustomerId" });

            migrationBuilder.CreateIndex(
                name: "IX_MatchRecords_CourtId",
                table: "MatchRecords",
                column: "CourtId");

            migrationBuilder.CreateIndex(
                name: "IX_MatchRecords_OpenMatchId",
                table: "MatchRecords",
                column: "OpenMatchId",
                unique: true,
                filter: "[OpenMatchId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_MatchRecords_RefereeUserId_Date",
                table: "MatchRecords",
                columns: new[] { "RefereeUserId", "Date" });

            migrationBuilder.CreateIndex(
                name: "IX_MatchRecords_ReservationId",
                table: "MatchRecords",
                column: "ReservationId",
                unique: true,
                filter: "[ReservationId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_MatchVideos_MatchId",
                table: "MatchVideos",
                column: "MatchId",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchTemplates_CourtId",
                table: "OpenMatchTemplates",
                column: "CourtId",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatchTemplates_IsEnabled",
                table: "OpenMatchTemplates",
                column: "IsEnabled");

            migrationBuilder.CreateIndex(
                name: "IX_RefereeProfiles_Area_IsActive",
                table: "RefereeProfiles",
                columns: new[] { "Area", "IsActive" });

            migrationBuilder.CreateIndex(
                name: "IX_RefereeProfiles_SubjectId",
                table: "RefereeProfiles",
                column: "SubjectId",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_VideoUploadJobs_Status_CreatedAtUtc",
                table: "VideoUploadJobs",
                columns: new[] { "Status", "CreatedAtUtc" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "MatchPlayerStats");

            migrationBuilder.DropTable(
                name: "MatchVideos");

            migrationBuilder.DropTable(
                name: "OpenMatchTemplates");

            migrationBuilder.DropTable(
                name: "RefereeProfiles");

            migrationBuilder.DropTable(
                name: "VideoUploadJobs");

            migrationBuilder.DropTable(
                name: "MatchRecords");

            migrationBuilder.DropIndex(
                name: "IX_OpenMatches_CourtId_Date_TemplateId",
                table: "OpenMatches");

            migrationBuilder.DropColumn(
                name: "AwayScore",
                table: "TournamentMatches");

            migrationBuilder.DropColumn(
                name: "HomeScore",
                table: "TournamentMatches");

            migrationBuilder.DropColumn(
                name: "IsCompleted",
                table: "TournamentMatches");

            migrationBuilder.DropColumn(
                name: "AssignedTeam",
                table: "OpenMatchPlayers");

            migrationBuilder.DropColumn(
                name: "TemplateId",
                table: "OpenMatches");

            migrationBuilder.DropColumn(
                name: "Version",
                table: "OpenMatches");

            migrationBuilder.DropColumn(
                name: "IsYallaMatchHosted",
                table: "FriendlyTournaments");

            migrationBuilder.CreateIndex(
                name: "IX_OpenMatches_CourtId",
                table: "OpenMatches",
                column: "CourtId");
        }
    }
}
