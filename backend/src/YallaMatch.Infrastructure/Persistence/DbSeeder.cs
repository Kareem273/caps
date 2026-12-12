using Microsoft.EntityFrameworkCore;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Security;

namespace YallaMatch.Infrastructure.Persistence;

public static class DbSeeder
{
    public static async Task SeedAsync(YallaMatchDbContext db, bool seedDevelopmentAccounts)
    {
        if (!seedDevelopmentAccounts) return;

        var superAdmin = await EnsureAdminAccountAsync(db, "superadmin@yallamatch.local", "Admin@12345", UserRole.SuperAdmin);
        var defaultOwner = await EnsureAdminAccountAsync(db, "admin@yallamatch.local", "Admin@12345", UserRole.CourtOwner);

        var defaultVenue = await db.Venues.FirstOrDefaultAsync(v => v.OwnerAdminId == defaultOwner.Id);
        if (defaultVenue is null)
        {
            defaultVenue = new Venue
            {
                OwnerAdminId = defaultOwner.Id,
                Name = "ElSewedy Sports Complex",
                Place = "مجمع السويدي الرياضي",
                TimeZoneId = "Africa/Cairo"
            };
            db.Venues.Add(defaultVenue);
            db.VenueMemberships.Add(new VenueMembership
            {
                VenueId = defaultVenue.Id,
                AdminId = defaultOwner.Id,
                Role = VenueRole.Owner,
                AssignedByAdminId = superAdmin.Id
            });
        }

        await db.SaveChangesAsync();

        // Backfill any legacy courts without a VenueId to the default owner's venue.
        var orphanCourts = await db.Courts.Where(c => c.VenueId == null).ToListAsync();
        if (orphanCourts.Count > 0)
        {
            foreach (var court in orphanCourts)
            {
                court.VenueId = defaultVenue.Id;
            }
            await db.SaveChangesAsync();
        }

        // Normalize legacy SportType string values stored prior to the 5-sport enum update.
        if (db.Database.IsRelational())
        {
            await db.Database.ExecuteSqlRawAsync("""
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
        }

        // Seed starter courts only when a fresh development database has no courts yet.
        if (!await db.Courts.AnyAsync())
        {
            db.Courts.AddRange(
                new Court
                {
                    VenueId = defaultVenue.Id,
                    Name = "ElSewedy Arena 1",
                    Place = "مجمع السويدي الرياضي",
                    SportType = CourtSportType.Football,
                    Price = 350m,
                    LocationUrl = "https://maps.google.com/?q=30.0587,31.3260",
                    PaymentPhone = "+20 100 000 0000"
                },
                new Court
                {
                    VenueId = defaultVenue.Id,
                    Name = "ElSewedy Padel Court",
                    Place = "مجمع السويدي الرياضي",
                    SportType = CourtSportType.Padel,
                    Price = 280m,
                    LocationUrl = "https://maps.google.com/?q=30.0587,31.3260",
                    PaymentPhone = "+20 100 000 0000"
                });
            await db.SaveChangesAsync();
        }

        if (!await db.FriendlyTournaments.AnyAsync())
        {
            var footballCourt = await db.Courts.FirstOrDefaultAsync(c => c.IsActive && c.SportType == CourtSportType.Football)
                ?? await db.Courts.FirstOrDefaultAsync(c => c.IsActive);
            var padelCourt = await db.Courts.FirstOrDefaultAsync(c => c.IsActive && c.SportType == CourtSportType.Padel)
                ?? footballCourt;

            if (footballCourt is not null)
            {
                var startDay1 = DateTimeOffset.UtcNow.AddDays(4);
                var startDay2 = DateTimeOffset.UtcNow.AddDays(5);

                db.FriendlyTournaments.Add(new FriendlyTournament
                {
                    VenueId = footballCourt.VenueId,
                    CourtId = footballCourt.Id,
                    Title = "تحدي 5×5 الودي",
                    SportType = footballCourt.SportType,
                    Format = "Knockout",
                    Level = "All levels",
                    MatchDays = "Fri & Sat",
                    SchedulingMode = "AllAtOnce",
                    DurationDays = 2,
                    Date = startDay1.ToString("yyyy-MM-dd"),
                    EndDate = startDay1.AddDays(1).ToString("yyyy-MM-dd"),
                    FromHour = 20,
                    ToHour = 21,
                    CourtBookingPrice = footballCourt.Price * 2m,
                    TeamShareAmount = footballCourt.Price,
                    ActivationFeeAmount = 100m,
                    ActivationPaymentStatus = PaymentStatus.Approved,
                    MaxTeams = 8,
                    Status = FriendlyTournamentStatus.Open,
                    RegistrationDeadlineUtc = startDay1.AddHours(-48),
                    PaymentDeadlineUtc = startDay1.AddHours(-24)
                });

                if (padelCourt is not null)
                {
                    db.FriendlyTournaments.Add(new FriendlyTournament
                    {
                        VenueId = padelCourt.VenueId,
                        CourtId = padelCourt.Id,
                        Title = "لقاء البادل الودي",
                        SportType = padelCourt.SportType,
                        Format = "League (Round Robin)",
                        Level = "Casual",
                        MatchDays = "Saturday",
                        SchedulingMode = "PerMatch",
                        DurationDays = 1,
                        Date = startDay2.ToString("yyyy-MM-dd"),
                        EndDate = startDay2.ToString("yyyy-MM-dd"),
                        FromHour = 19,
                        ToHour = 20,
                        CourtBookingPrice = padelCourt.Price * 2m,
                        TeamShareAmount = padelCourt.Price,
                        ActivationFeeAmount = 100m,
                        ActivationPaymentStatus = PaymentStatus.Approved,
                        MaxTeams = 6,
                        Status = FriendlyTournamentStatus.Open,
                        RegistrationDeadlineUtc = startDay2.AddHours(-48),
                        PaymentDeadlineUtc = startDay2.AddHours(-24)
                    });
                }

                await db.SaveChangesAsync();
            }
        }
    }

    private static async Task<Admin> EnsureAdminAccountAsync(
        YallaMatchDbContext db,
        string email,
        string password,
        UserRole role)
    {
        var admin = await db.Admins.FirstOrDefaultAsync(a => a.Email == email);
        if (admin is null)
        {
            admin = new Admin { Email = email };
            db.Admins.Add(admin);
        }

        var login = await db.LoginAccounts.FirstOrDefaultAsync(a => a.Email == email);
        if (login is null)
        {
            db.LoginAccounts.Add(new LoginAccount
            {
                SubjectId = admin.Id,
                Email = email,
                PasswordHash = Passwords.Hash(password),
                Role = role
            });
        }
        else if (login.SubjectId == Guid.Empty)
        {
            login.SubjectId = admin.Id;
        }

        return admin;
    }
}

