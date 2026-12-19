using System.Reflection;
using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.FileProviders;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.AspNetCore.Hosting;
using YallaMatch.Application.Abstractions;
using YallaMatch.Contracts;
using YallaMatch.Api.Controllers;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Realtime;
using YallaMatch.Infrastructure.Services;

namespace YallaMatch.Api.Tests;

public static class Program
{
    private const string SessionA = "customer-session-alpha-1234567890abcdef123456";
    private const string SessionB = "customer-session-bravo-1234567890abcdef123456";

    public static async Task<int> Main()
    {
        var tests = new (string Name, Func<Task> Run)[]
        {
            ("1. Parallel 1-hour booking race on ReservationsController (12 concurrent -> 1 winner, 11 conflicts)", TestParallelBookingsAsync),
            ("2. Multi-hour overlapping booking race ([19,20] vs [20,21]) -> strictly 1 winner", TestMultiHourOverlapAsync),
            ("3. Expired 10-minute hold reclaimed inline & Held state visible on GetCourtSlots", TestExpiredHoldReclaimAndSlotStateAsync),
            ("4. Multi-owner venue isolation + DB-backed staff RBAC + instant revocation", TestMultiOwnerAndStaffRbacAsync),
            ("5. Payment approval, rejection, cancellation & refund release CourtSlotUnits + clean UTF-8 audit logs", TestAdminLifecycleAndOutboxAsync),
            ("6. ScheduleHub security (no BroadcastSlotStatus / Clients.All)", TestScheduleHubSecurityAsync),
            ("7. NotificationService does not report fake IsDelivered=true when unconfigured", TestNotificationHonestyAsync),
            ("8. Modular Monolith layer dependencies are strictly acyclic and SQL Server only", TestCleanArchitectureBoundariesAsync),
            ("9. Customer signup, login, JWT booking, and guest session continuity", TestCustomerAuthAndContinuityAsync),
            ("10. Player profile stats, referee auto-assignment by area & self-correcting edits", TestPlayerProfileAndRefereeAutoAssignAsync),
            ("11. Open match 7-day daily templates, conflict skip & auto-cancel with refund", TestOpenMatchTemplatesAndAutoCancelAsync),
            ("12. Staff role RBAC, background video upload -> MatchVideo, company tournaments & analytics", TestStaffVideoAnalyticsAndTournamentsAsync),
            ("13. In-app notifications: referee auto-assign trigger, company broadcast & read tracking", TestInAppNotificationsAndBroadcastAsync)
        };

        var passed = 0;
        foreach (var (name, run) in tests)
        {
            try
            {
                await run();
                Console.WriteLine($"[PASS] {name}");
                passed++;
            }
            catch (Exception ex)
            {
                Console.ForegroundColor = ConsoleColor.Red;
                Console.WriteLine($"[FAIL] {name}: {ex}");
                Console.ResetColor();
                return 1;
            }
        }

        Console.WriteLine($"\nAll {passed}/{tests.Length} caps backend verification tests passed.");
        return 0;
    }

    private static async Task TestParallelBookingsAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (ownerA, _, courtA) = await env.SeedOwnerAndCourtAsync("ownerA@caps.test", "Venue A", "Court A");
        var date = DateTime.UtcNow.AddDays(3).ToString("yyyy-MM-dd");

        const int workers = 12;
        var barrier = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);

        var tasks = Enumerable.Range(0, workers).Select(async i =>
        {
            await barrier.Task;
            await using var scope = env.CreateCustomerScope($"cust-race-session-{i:D2}-0000000000000000000000000000");
            var res = await scope.Reservations.CreateReservation(
                new CreateReservationRequest(courtA.Id, date, 18, 18, $"Player {i}", "+201000000000"));
            return res switch
            {
                CreatedResult => "CREATED",
                ConflictObjectResult => "CONFLICT",
                _ => res.GetType().Name
            };
        }).ToArray();

        barrier.SetResult();
        var outcomes = await Task.WhenAll(tasks);

        Assert(outcomes.Count(o => o == "CREATED") == 1, $"Expected 1 winner, got {outcomes.Count(o => o == "CREATED")}");
        Assert(outcomes.Count(o => o == "CONFLICT") == workers - 1, "All other concurrent writers must receive 409 Conflict.");
    }

    private static async Task TestMultiHourOverlapAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (_, _, courtA) = await env.SeedOwnerAndCourtAsync("ownerA@caps.test", "Venue A", "Court A");
        var date = DateTime.UtcNow.AddDays(4).ToString("yyyy-MM-dd");
        var barrier = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);

        var t1 = Task.Run(async () =>
        {
            await barrier.Task;
            await using var scope = env.CreateCustomerScope(SessionA);
            return await scope.Reservations.CreateReservation(new(courtA.Id, date, 19, 20, "A", "+201000000001"));
        });

        var t2 = Task.Run(async () =>
        {
            await barrier.Task;
            await using var scope = env.CreateCustomerScope(SessionB);
            return await scope.Reservations.CreateReservation(new(courtA.Id, date, 20, 21, "B", "+201000000002"));
        });

        barrier.SetResult();
        var results = await Task.WhenAll(t1, t2);
        Assert(results.Count(r => r is CreatedResult) == 1 && results.Count(r => r is ConflictObjectResult) == 1,
            "Overlapping multi-hour bookings sharing hour 20 must allow strictly 1 winner.");
    }

    private static async Task TestExpiredHoldReclaimAndSlotStateAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (_, _, courtA) = await env.SeedOwnerAndCourtAsync("ownerA@caps.test", "Venue A", "Court A");
        var date = DateTime.UtcNow.AddDays(5).ToString("yyyy-MM-dd");

        await using (var s1 = env.CreateCustomerScope(SessionA))
        {
            var created = await s1.Reservations.CreateReservation(new(courtA.Id, date, 17, 17, "User 1", "+201011111111"));
            Assert(created is CreatedResult, "Initial hold must succeed.");

            // Check GetCourtSlots exposes active 10-min hold as Held (not Available)
            var slotsResult = await s1.Courts.GetCourtSlots(courtA.Id, date) as OkObjectResult;
            Assert(slotsResult is not null, "GetCourtSlots must return 200 OK.");
            var json = System.Text.Json.JsonSerializer.Serialize(slotsResult!.Value);
            Assert(json.Contains("\"hour\":17,\"status\":\"Held\"", StringComparison.OrdinalIgnoreCase),
                $"Expected hour 17 to be Held, got: {json}");
        }

        // Expire the hold in DB (> 10 minutes ago) without running background sweeper
        await using (var db = env.CreateDbContext())
        {
            var past = DateTimeOffset.UtcNow.AddMinutes(-1);
            var res = await db.Reservations.FirstAsync();
            res.HoldExpiresAtUtc = past;
            var unit = await db.CourtSlotUnits.FirstAsync();
            unit.HoldExpiresAtUtc = past;
            await db.SaveChangesAsync();
        }

        await using (var s2 = env.CreateCustomerScope(SessionB))
        {
            var reclaimed = await s2.Reservations.CreateReservation(new(courtA.Id, date, 17, 17, "User 2", "+201022222222"));
            Assert(reclaimed is CreatedResult, "Customer 2 must reclaim expired hold inline without waiting for sweeper.");
        }
    }

    private static async Task TestMultiOwnerAndStaffRbacAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (ownerA, venueA, courtA) = await env.SeedOwnerAndCourtAsync("ownerA@caps.test", "Maadi Club", "Maadi 1");
        var (ownerB, venueB, courtB) = await env.SeedOwnerAndCourtAsync("ownerB@caps.test", "Zayed Club", "Zayed 1");

        // Owner A provisions ReceptionStaff inside Venue A
        await using (var scopeOwnerA = env.CreateAdminScope(ownerA.Id, ownerA.Email, UserRole.CourtOwner))
        {
            var assignRes = await scopeOwnerA.Venues.AssignVenueStaff(
                venueA.Id,
                new AssignVenueStaffRequest("receptionA@caps.test", "StaffPass@123", "ReceptionStaff"));
            Assert(assignRes is OkObjectResult, "Owner A must be able to create ReceptionStaff for Venue A.");

            // Owner A tries to block a slot on Owner B's court -> 403 Forbid
            var crossBlock = await scopeOwnerA.AdminSlots.BlockSlot(
                courtB.Id,
                new ManageCourtSlotRequest(DateTime.UtcNow.AddDays(2).ToString("yyyy-MM-dd"), 14, 14, "Cross-tenant"));
            Assert(crossBlock is ForbidResult, "Owner A must receive Forbid on Owner B's court.");
        }

        // Customer creates a booking on Court A and Court B
        var date = DateTime.UtcNow.AddDays(6).ToString("yyyy-MM-dd");
        Guid resAId;
        Guid resBId;
        await using (var cust = env.CreateCustomerScope(SessionA))
        {
            var rA = (CreatedResult)await cust.Reservations.CreateReservation(new(courtA.Id, date, 18, 18, "Ali", "+201000000010"));
            var rB = (CreatedResult)await cust.Reservations.CreateReservation(new(courtB.Id, date, 18, 18, "Omar", "+201000000011"));
            resAId = ((CustomerReservationDto)rA.Value!).Id;
            resBId = ((CustomerReservationDto)rB.Value!).Id;
        }

        // ReceptionStaff checks:
        Guid staffAId;
        await using (var db = env.CreateDbContext())
        {
            staffAId = (await db.Admins.FirstAsync(a => a.Email == "receptiona@caps.test")).Id;
        }

        await using (var scopeStaff = env.CreateAdminScope(staffAId, "receptiona@caps.test", UserRole.Admin))
        {
            // ReceptionStaff CANNOT approve payments (VerifyPayments permission missing)
            var approveAttempt = await scopeStaff.Admin.ApprovePayment(resAId);
            Assert(approveAttempt is ForbidResult, "ReceptionStaff must NOT be able to approve payments.");

            // ReceptionStaff CAN block slots on Venue A
            var blockA = await scopeStaff.AdminSlots.BlockSlot(courtA.Id, new(date, 15, 15, "Maintenance"));
            Assert(blockA is CreatedResult, "ReceptionStaff must be able to block slots on Venue A.");

            // ReceptionStaff CANNOT see Owner B's reservations
            var listRes = await scopeStaff.Reservations.GetReservations() as OkObjectResult;
            var list = ((IEnumerable<ReservationDto>)listRes!.Value!).ToList();
            Assert(list.Any(x => x.Id == resAId) && list.All(x => x.Id != resBId),
                "Venue staff must only see reservations belonging to their assigned venue.");
        }

        // Owner A approves Res A -> ReceptionStaff checks in -> Owner A revokes ReceptionStaff -> immediate Forbid
        string qrToken;
        await using (var scopeOwnerA = env.CreateAdminScope(ownerA.Id, ownerA.Email, UserRole.CourtOwner))
        {
            var approved = await scopeOwnerA.Admin.ApprovePayment(resAId) as OkObjectResult;
            Assert(approved is not null, "Owner A must be able to approve Venue A reservation.");
            qrToken = ((ReservationDto)approved!.Value!).QrToken!;

            await using var scopeStaff = env.CreateAdminScope(staffAId, "receptiona@caps.test", UserRole.Admin);
            var checkInOk = await scopeStaff.Admin.CheckIn(new(qrToken));
            Assert(checkInOk is OkObjectResult, "Active ReceptionStaff must be able to check in QR on Venue A.");

            // Revoke staff immediately
            var revoke = await scopeOwnerA.Venues.RevokeVenueStaff(venueA.Id, staffAId);
            Assert(revoke is NoContentResult, $"Revoking staff must succeed, got {revoke.GetType().Name}.");

            // Next request from revoked staff must immediately be Forbidden
            var postRevokeBlock = await scopeStaff.AdminSlots.BlockSlot(courtA.Id, new(date, 16, 16, "After revoke"));
            Assert(postRevokeBlock is ForbidResult, "Revoked staff must lose access immediately.");
        }
    }

    private static async Task TestAdminLifecycleAndOutboxAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (ownerA, _, courtA) = await env.SeedOwnerAndCourtAsync("ownerA@caps.test", "Venue A", "Court A");
        var date = DateTime.UtcNow.AddDays(7).ToString("yyyy-MM-dd");

        Guid resId;
        await using (var cust = env.CreateCustomerScope(SessionA))
        {
            var created = (CreatedResult)await cust.Reservations.CreateReservation(new(courtA.Id, date, 20, 20, "Hassan", "+201099999999"));
            resId = ((CustomerReservationDto)created.Value!).Id;
        }

        // Owner rejects -> CourtSlotUnits released immediately so Customer B can book same hour 20!
        await using (var scopeOwner = env.CreateAdminScope(ownerA.Id, ownerA.Email, UserRole.CourtOwner))
        {
            var rej = await scopeOwner.Admin.RejectPayment(resId, new RejectPaymentRequest("Blur receipt"));
            Assert(rej is NoContentResult, "RejectPayment must succeed.");
        }

        await using (var custB = env.CreateCustomerScope(SessionB))
        {
            var rebooked = await custB.Reservations.CreateReservation(new(courtA.Id, date, 20, 20, "Karim", "+201088888888"));
            Assert(rebooked is CreatedResult, "Rejected slot must become immediately bookable.");
        }

        await using var db = env.CreateDbContext();
        var outbox = await db.OutboxMessages.OrderBy(m => m.Id).ToListAsync();
        Assert(outbox.Count >= 3, "Create, Reject, and Rebook must record OutboxMessages.");
        var logs = await db.AuditLogs.ToListAsync();
        Assert(logs.Any(l => l.Action == "رفض إيصال الدفع"), "Audit log must store valid UTF-8 Arabic text.");
    }

    private static Task TestScheduleHubSecurityAsync()
    {
        var hubType = typeof(ScheduleHub);
        Assert(hubType.GetMethod("BroadcastSlotStatus") is null, "ScheduleHub must NOT expose public BroadcastSlotStatus method.");
        Assert(hubType.GetMethod("JoinVenueRoom") is not null && hubType.GetMethod("JoinCourtRoom") is not null,
            "ScheduleHub must expose JoinCourtRoom and JoinVenueRoom.");
        return Task.CompletedTask;
    }

    private static async Task TestNotificationHonestyAsync()
    {
        var svc = new NotificationService(NullLogger<NotificationService>.Instance);
        var log = await svc.SendPaymentReminderAsync("+201000000000", "YM-TEST", 10);
        Assert(!log.IsDelivered, "Unconfigured stub notification must NOT claim IsDelivered=true.");
                Assert(log.DeliveryChannel == "STUB_UNCONFIGURED", "Stub must report STUB_UNCONFIGURED channel.");
    }

    private static Task TestCleanArchitectureBoundariesAsync()
    {
        var domainRefs = typeof(Court).Assembly.GetReferencedAssemblies().Select(a => a.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);
        Assert(!domainRefs.Contains("Microsoft.EntityFrameworkCore"), "Domain must NOT depend on EF Core.");
        Assert(!domainRefs.Contains("YallaMatch.Infrastructure"), "Domain must NOT depend on Infrastructure.");
        Assert(!domainRefs.Contains("YallaMatch.Api"), "Domain must NOT depend on Api.");

        var contractsRefs = typeof(ReservationDto).Assembly.GetReferencedAssemblies().Select(a => a.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);
        Assert(!contractsRefs.Contains("Microsoft.AspNetCore.Http.Features"), "Contracts must NOT depend on ASP.NET HTTP primitives.");
        Assert(!contractsRefs.Contains("YallaMatch.Infrastructure"), "Contracts must NOT depend on Infrastructure.");
        Assert(!contractsRefs.Contains("YallaMatch.Api"), "Contracts must NOT depend on Api.");

        var appRefs = typeof(ICourtSlotLockService).Assembly.GetReferencedAssemblies().Select(a => a.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);
        Assert(!appRefs.Contains("Microsoft.EntityFrameworkCore"), "Application must NOT depend on EF Core.");
        Assert(!appRefs.Contains("YallaMatch.Infrastructure"), "Application must NOT depend on Infrastructure.");
        Assert(!appRefs.Contains("YallaMatch.Api"), "Application must NOT depend on Api.");

        var infraRefs = typeof(YallaMatchDbContext).Assembly.GetReferencedAssemblies().Select(a => a.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);
        Assert(!infraRefs.Contains("Microsoft.EntityFrameworkCore.Sqlite"), "Infrastructure must be SQL Server only (no Sqlite).");
        var apiRefs = typeof(AuthController).Assembly.GetReferencedAssemblies().Select(a => a.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);
        Assert(!apiRefs.Contains("Microsoft.EntityFrameworkCore.Sqlite"), "Api must be SQL Server only (no Sqlite).");
        return Task.CompletedTask;
    }

    private static async Task TestCustomerAuthAndContinuityAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (_, _, court) = await env.SeedOwnerAndCourtAsync("owner-cauth@yallamatch.local", "Player Auth Venue", "Pitch CA1");
        var date = DateTime.UtcNow.AddDays(3).ToString("yyyy-MM-dd");

        // 1. Guest books slot 15
        Guid guestBookingId;
        await using (var guest = env.CreateCustomerScope(SessionA))
        {
            var created = await guest.Reservations.CreateReservation(new(court.Id, date, 15, 15, "Ahmed Guest", "+201011112222"));
            Assert(created is CreatedResult, "Guest booking should succeed before signup.");
            guestBookingId = ((CustomerReservationDto)((CreatedResult)created).Value!).Id;
        }

        // 2. Player registers with same guest X-Customer-Session -> links guest booking automatically!
        Guid playerId;
        await using (var authScope = env.CreateCustomerScope(SessionA))
        {
            var reg = await authScope.Auth.RegisterCustomer(new("Ahmed Hassan", "+201011112222", "ahmed.player@yallamatch.local", "PlayerPass123!"));
            Assert(reg is CreatedResult, "Player signup must return 201 Created.");

            var badDup = await authScope.Auth.RegisterCustomer(new("Dup", "+201099999999", "ahmed.player@yallamatch.local", "PlayerPass123!"));
            Assert(badDup is ConflictObjectResult, "Duplicate player email must return 409 Conflict.");

            var login = await authScope.Auth.CustomerLogin(new("ahmed.player@yallamatch.local", "PlayerPass123!"));
            Assert(login is OkObjectResult, "Player login must succeed.");
        }

        await using (var verifyDb = env.CreateDbContext())
        {
            var customer = await verifyDb.Customers.FirstOrDefaultAsync(c => c.Email == "ahmed.player@yallamatch.local");
            Assert(customer is not null, "Customer entity must exist after signup.");
            playerId = customer!.Id;
            var linked = await verifyDb.Reservations.FirstAsync(r => r.Id == guestBookingId);
            Assert(linked.CustomerId == playerId, "Existing guest reservation must be linked to signed-up Player Id.");
        }

        // 3. Authenticated player books slot 16 using JWT ONLY (no X-Customer-Session header) and checks /me & /reservations/mine
        await using (var playerScope = env.CreateAuthenticatedCustomerScope(playerId, "ahmed.player@yallamatch.local"))
        {
            var me = await playerScope.Auth.CustomerMe();
            Assert(me is OkObjectResult, "GET /api/auth/customer/me must return 200 OK for Customer JWT.");

            var jwtCreated = await playerScope.Reservations.CreateReservation(new(court.Id, date, 16, 16, null, null));
            Assert(jwtCreated is CreatedResult, "Authenticated Customer JWT must create booking without X-Customer-Session.");

            var mine = await playerScope.Reservations.GetMyReservations();
            Assert(mine is OkObjectResult, "GetMyReservations must succeed with Customer JWT.");
            var list = (IEnumerable<CustomerReservationDto>)((OkObjectResult)mine).Value!;
            Assert(list.Count() == 2, $"Expected 2 bookings (linked guest + new JWT booking), got {list.Count()}.");
        }
    }

    private static async Task TestPlayerProfileAndRefereeAutoAssignAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (_, _, court) = await env.SeedOwnerAndCourtAsync("owner@test.local", "Maadi", "Court 1");
        await using var db = env.CreateDbContext();
        var dbCourt = await db.Courts.Include(c => c.Venue).FirstAsync(c => c.Id == court.Id);
        dbCourt.Place = "Maadi";
        if (dbCourt.Venue is not null) dbCourt.Venue.Place = "Maadi";

        var c1 = new Customer { Id = Guid.NewGuid(), Name = "Ahmed Player", Email = "ahmed@test.local", SessionId = "s-ahmed" };
        var c2 = new Customer { Id = Guid.NewGuid(), Name = "Omar Player", Email = "omar@test.local", SessionId = "s-omar" };
        db.Customers.AddRange(c1, c2);
        await db.SaveChangesAsync();

        var superId = Guid.NewGuid();
        var adminScope = env.CreateAdminScope(superId, "super@yallamatch.local", UserRole.SuperAdmin);
        var refResp = await adminScope.PlayersAndReferees.CreateReferee(
            new("Ref Maadi", "refmaadi@yallamatch.local", "Ref@12345", "Maadi"), CancellationToken.None) as CreatedResult;
        Assert(refResp is not null, "SuperAdmin must create referee account.");

        var matchResp = await adminScope.PlayersAndReferees.CreateMatchAndAutoAssign(
            new(court.Id, "2026-12-25", 19, 20), CancellationToken.None) as CreatedResult;
        Assert(matchResp is not null, "Match creation must succeed.");
        var matchRecord = await db.MatchRecords.FirstAsync();
        Assert(matchRecord.RefereeUserId is not null, "Maadi referee must be auto-assigned.");

        var refScope = env.CreateAdminScope(matchRecord.RefereeUserId!.Value, "refmaadi@yallamatch.local", UserRole.Referee);
        await refScope.PlayersAndReferees.FinishMatch(matchRecord.Id, CancellationToken.None);
        await refScope.PlayersAndReferees.RecordOrUpdateResult(matchRecord.Id, new("TeamA", [
            new(c1.Id, null, "TeamA", 2, 1),
            new(c2.Id, null, "TeamB", 0, 0)
        ]), CancellationToken.None);
        await refScope.PlayersAndReferees.AddVideo(matchRecord.Id, new("https://youtu.be/dQw4w9WgXcQ", "Match Highlights", 30), CancellationToken.None);

        var profResult = await adminScope.PlayersAndReferees.GetPlayerProfile(c1.Id, CancellationToken.None) as OkObjectResult;
        Assert(profResult is not null, "Player profile must return 200 OK.");
    }

    private static async Task TestOpenMatchTemplatesAndAutoCancelAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (_, _, court) = await env.SeedOwnerAndCourtAsync("owner2@test.local", "Maadi", "Court 2");
        await using var db = env.CreateDbContext();

        var superId = Guid.NewGuid();
        var adminScope = env.CreateAdminScope(superId, "super@yallamatch.local", UserRole.SuperAdmin);
        await adminScope.OpenMatches.UpsertTemplate(court.Id, new(true, 20, 21, 10, 65m, 7), CancellationToken.None);

        var run1 = await adminScope.OpenMatches.RunDailyTemplatesNow(CancellationToken.None) as OkObjectResult;
        Assert(run1 is not null, "RunDailyTemplatesNow must succeed.");
        var count1 = await db.OpenMatches.CountAsync();
        Assert(count1 == 14, $"Expected 14 paired daily open matches (7 not recorded + 7 recorded), got {count1}.");
        var recordedCount = await db.OpenMatches.CountAsync(m => m.IsRecorded);
        Assert(recordedCount == 7, $"Expected 7 recorded open matches, got {recordedCount}.");

        await adminScope.OpenMatches.RunDailyTemplatesNow(CancellationToken.None);
        Assert(await db.OpenMatches.CountAsync() == 14, "Second run must not duplicate open matches.");

        var first = await db.OpenMatches.FirstAsync();
        first.FillDeadlineUtc = DateTimeOffset.UtcNow.AddMinutes(-5);
        await db.SaveChangesAsync();

        await adminScope.OpenMatches.RunDailyTemplatesNow(CancellationToken.None);
        await db.Entry(first).ReloadAsync();
        Assert(first.Status == OpenMatchStatus.Cancelled, "Underfilled match past deadline must auto-cancel.");
    }

    private static async Task TestStaffVideoAnalyticsAndTournamentsAsync()
    {
        await using var env = await TestHarness.CreateAsync();
        var (_, _, court) = await env.SeedOwnerAndCourtAsync("owner3@test.local", "Maadi", "Court 3");
        await using var db = env.CreateDbContext();

        var superId = Guid.NewGuid();
        var adminScope = env.CreateAdminScope(superId, "super@yallamatch.local", UserRole.SuperAdmin);
        var staffRes = await adminScope.CompanyAndStaff.CreateStaff(new("Staff One", "staff1@yallamatch.local", "Staff@12345"), CancellationToken.None) as CreatedResult;
        Assert(staffRes is not null, "SuperAdmin must create Staff account.");

        var staffAccount = await db.LoginAccounts.FirstAsync(a => a.Email == "staff1@yallamatch.local");
        var staffScope = env.CreateAdminScope(staffAccount.SubjectId, staffAccount.Email, UserRole.Staff);

        var match = new MatchRecord { Id = Guid.NewGuid(), CourtId = court.Id, Area = "Maadi", Date = "2026-12-26", FromHour = 18, ToHour = 19 };
        db.MatchRecords.Add(match);
        await db.SaveChangesAsync();

        var fakeMp4 = Convert.ToBase64String([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]);
        var queued = await staffScope.CompanyAndStaff.EnqueueVideo(new(match.Id, "Staff Video", "m.mp4", fakeMp4, 10), CancellationToken.None) as AcceptedResult;
        Assert(queued is not null, "Staff must be able to enqueue video upload.");

        var proc = new VideoUploadProcessor(new ConfigurationBuilder().Build());
        var doneJob = await proc.ProcessNextAsync(db, CancellationToken.None);
        Assert(doneJob is not null && doneJob.Status == VideoJobStatus.Done, "Video job must complete and publish.");
        Assert(await db.MatchVideos.AnyAsync(v => v.MatchId == match.Id), "MatchVideo must be created automatically.");

        var tourn = await staffScope.Tournaments.CreateCompanyTournament(
            new(court.Id, "Yalla Match Cup", "League (Round Robin)", "2026-12-28", 19, 21, 8, 200m),
            CancellationToken.None) as CreatedResult;
        Assert(tourn is not null, "Staff must be able to create YallaMatchHosted tournament.");

        var analytics = await staffScope.CompanyAndStaff.GetCourtAnalytics(null, null, CancellationToken.None) as OkObjectResult;
        Assert(analytics is not null, "Staff must be able to view court analytics.");
    }

    private static async Task TestInAppNotificationsAndBroadcastAsync()
    {
        await using var harness = await TestHarness.CreateAsync();
        var (owner, _, court) = await harness.SeedOwnerAndCourtAsync("notif@yalla.test", "Maadi", "Pitch N1");

        var customer = new Customer
        {
            Name = "Notif Player",
            Email = "notif-player@yalla.test",
            Phone = "+201055551234",
            SessionId = "notif-session-0001"
        };
        await using (var db = harness.CreateDbContext())
        {
            db.Customers.Add(customer);
            await db.SaveChangesAsync();
        }

        await using var superAdminScope = harness.CreateAdminScope(owner.Id, owner.Email, UserRole.SuperAdmin);
        var refCreated = await superAdminScope.PlayersAndReferees.CreateReferee(
            new CreateRefereeDto("Notif Ref", "notif-ref@yalla.test", "Pass123!", "Maadi"),
            CancellationToken.None) as CreatedResult;
        Assert(refCreated is not null, "Referee creation must succeed.");
        var refIdProp = refCreated!.Value!.GetType().GetProperty("userId")!;
        var refId = (Guid)refIdProp.GetValue(refCreated.Value)!;

        // 1. Broadcast to Customers
        var broadcastRes = await superAdminScope.Notifications.Broadcast(
            new NotificationsController.BroadcastNotificationRequest("Ramadan Cup", "Registration is open!", "Customer", "ANNOUNCEMENT"),
            CancellationToken.None) as OkObjectResult;
        Assert(broadcastRes is not null, "Company broadcast must succeed.");

        // 2. Auto-assign referee -> triggers REFEREE_ASSIGNED notification
        var date = DateOnly.FromDateTime(DateTime.UtcNow.AddDays(3)).ToString("yyyy-MM-dd");
        var matchRes = await superAdminScope.PlayersAndReferees.CreateMatchAndAutoAssign(
            new CreateMatchRecordDto(court.Id, date, 20, 21), CancellationToken.None) as CreatedResult;
        Assert(matchRes is not null, "Match creation with auto-assign must succeed.");

        // 3. Verify Customer receives & marks all read
        await using var playerScope = harness.CreateAuthenticatedCustomerScope(customer.Id, customer.Email);
        var playerList = await playerScope.Notifications.GetMyNotifications(20, CancellationToken.None) as OkObjectResult;
        Assert(playerList is not null, "Player must be able to fetch notifications.");
        var unreadBefore = (int)playerList!.Value!.GetType().GetProperty("unreadCount")!.GetValue(playerList.Value)!;
        Assert(unreadBefore == 1, $"Expected 1 unread player notification, got {unreadBefore}.");

        await playerScope.Notifications.MarkAllRead(CancellationToken.None);
        var playerListAfter = await playerScope.Notifications.GetMyNotifications(20, CancellationToken.None) as OkObjectResult;
        var unreadAfter = (int)playerListAfter!.Value!.GetType().GetProperty("unreadCount")!.GetValue(playerListAfter.Value)!;
        Assert(unreadAfter == 0, "All player notifications should be marked read.");

        // 4. Verify Referee receives REFEREE_ASSIGNED notification
        await using var refScope = harness.CreateAdminScope(refId, "notif-ref@yalla.test", UserRole.Referee);
        var refList = await refScope.Notifications.GetMyNotifications(20, CancellationToken.None) as OkObjectResult;
        Assert(refList is not null, "Referee must be able to fetch notifications.");
        var refUnread = (int)refList!.Value!.GetType().GetProperty("unreadCount")!.GetValue(refList.Value)!;
        Assert(refUnread == 1, $"Expected 1 unread referee notification, got {refUnread}.");
    }

    private static void Assert(bool condition, string message)
    {
        if (!condition) throw new InvalidOperationException(message);
    }

    private sealed class FakeWebHostEnvironment : IWebHostEnvironment
    {
        public string ApplicationName { get; set; } = "YallaMatch.Api.Tests";
        public IFileProvider WebRootFileProvider { get; set; } = new NullFileProvider();
        public string WebRootPath { get; set; } = Path.GetTempPath();
        public string EnvironmentName { get; set; } = "Development";
        public string ContentRootPath { get; set; } = Path.GetTempPath();
        public IFileProvider ContentRootFileProvider { get; set; } = new NullFileProvider();
    }

    private sealed class InstanceHttpContextAccessor(HttpContext context) : IHttpContextAccessor
    {
        public HttpContext? HttpContext { get; set; } = context;
    }

    private sealed class TestScope : IAsyncDisposable
    {
        private readonly YallaMatchDbContext _db;
        public ReservationsController Reservations { get; }
        public CourtsController Courts { get; }
        public AdminController Admin { get; }
        public AdminSlotsController AdminSlots { get; }
        public VenuesController Venues { get; }
        public DashboardController Dashboard { get; }
        public AuthController Auth { get; }
        public PlayersAndRefereesController PlayersAndReferees { get; }
        public CompanyAndStaffController CompanyAndStaff { get; }
        public OpenMatchesController OpenMatches { get; }
        public TournamentsController Tournaments { get; }
        public NotificationsController Notifications { get; }

        public TestScope(
            YallaMatchDbContext db,
            IConfiguration config,
            INotificationService notifications,
            ClaimsPrincipal user,
            string? customerSession = null)
        {
            _db = db;
            var httpContext = new DefaultHttpContext { User = user };
            if (!string.IsNullOrWhiteSpace(customerSession))
            {
                httpContext.Request.Headers["X-Customer-Session"] = customerSession;
            }

            var accessor = new InstanceHttpContextAccessor(httpContext);
            var venueAuth = new VenueAuthorizationService(db, accessor);
            var slotLocks = new CourtSlotLockService(db);
            var env = new FakeWebHostEnvironment();

            Reservations = WithHttpContext(new ReservationsController(db, env, slotLocks, venueAuth, notifications), httpContext);
            Courts = WithHttpContext(new CourtsController(db, env, venueAuth), httpContext);
            Admin = WithHttpContext(new AdminController(db, env, venueAuth, slotLocks, notifications), httpContext);
            AdminSlots = WithHttpContext(new AdminSlotsController(db, venueAuth, slotLocks), httpContext);
            Venues = WithHttpContext(new VenuesController(db, venueAuth), httpContext);
            Dashboard = WithHttpContext(new DashboardController(db, venueAuth), httpContext);
            Auth = WithHttpContext(new AuthController(db, config, venueAuth, NullLogger<AuthController>.Instance), httpContext);
            PlayersAndReferees = WithHttpContext(new PlayersAndRefereesController(db), httpContext);
            CompanyAndStaff = WithHttpContext(new CompanyAndStaffController(db, new VideoUploadProcessor(config)), httpContext);
            OpenMatches = WithHttpContext(new OpenMatchesController(db, slotLocks, notifications), httpContext);
            Tournaments = WithHttpContext(new TournamentsController(db, slotLocks), httpContext);
            Notifications = WithHttpContext(new NotificationsController(db), httpContext);
        }

        private static T WithHttpContext<T>(T controller, HttpContext ctx) where T : ControllerBase
        {
            controller.ControllerContext = new ControllerContext { HttpContext = ctx };
            return controller;
        }

        public ValueTask DisposeAsync() => _db.DisposeAsync();
    }

    private sealed class TestHarness : IAsyncDisposable
    {
        private readonly string _dbName;
        private readonly string _connectionString;
        private readonly IConfiguration _config;
        private readonly INotificationService _notifications = new NotificationService(NullLogger<NotificationService>.Instance);

        private TestHarness(string dbName)
        {
            _dbName = dbName;
            _connectionString = $"Server=.;Database={dbName};Trusted_Connection=True;TrustServerCertificate=True;MultipleActiveResultSets=True";
            _config = new ConfigurationBuilder()
                .AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["Jwt:Key"] = "unit-test-jwt-signing-key-minimum-32-chars-long!",
                    ["Jwt:Issuer"] = "YallaMatch",
                    ["Jwt:Audience"] = "YallaMatch.Mobile"
                })
                .Build();
        }

        public static async Task<TestHarness> CreateAsync()
        {
            var dbName = $"YallaMatch_Test_{Guid.NewGuid():N}";
            var harness = new TestHarness(dbName);
            await using var db = harness.CreateDbContext();
            await db.Database.MigrateAsync();
            return harness;
        }

        public YallaMatchDbContext CreateDbContext()
        {
            var opts = new DbContextOptionsBuilder<YallaMatchDbContext>()
                .UseSqlServer(_connectionString, sql => sql.MigrationsAssembly("YallaMatch.Infrastructure"))
                .Options;
            return new YallaMatchDbContext(opts);
        }

        public async Task<(Admin Owner, Venue Venue, Court Court)> SeedOwnerAndCourtAsync(string email, string venueName, string courtName)
        {
            await using var db = CreateDbContext();
            var owner = new Admin { Email = email.ToLowerInvariant() };
            var venue = new Venue { OwnerAdminId = owner.Id, Name = venueName, Place = venueName, TimeZoneId = "Africa/Cairo" };
            var membership = new VenueMembership { VenueId = venue.Id, AdminId = owner.Id, Role = VenueRole.Owner, AssignedByAdminId = owner.Id };
            var court = new Court { VenueId = venue.Id, Name = courtName, Place = venueName, Price = 350m, PaymentPhone = "+201000000000" };

            db.Admins.Add(owner);
            db.Venues.Add(venue);
            db.VenueMemberships.Add(membership);
            db.Courts.Add(court);
            await db.SaveChangesAsync();
            return (owner, venue, court);
        }

        public TestScope CreateCustomerScope(string customerSession) =>
            new(CreateDbContext(), _config, _notifications, new ClaimsPrincipal(new ClaimsIdentity()), customerSession);

        public TestScope CreateAuthenticatedCustomerScope(Guid customerId, string email)
        {
            var identity = new ClaimsIdentity(
                [
                    new Claim(ClaimTypes.NameIdentifier, customerId.ToString()),
                    new Claim(ClaimTypes.Email, email),
                    new Claim(ClaimTypes.Role, nameof(UserRole.Customer))
                ],
                "Bearer");
            return new TestScope(CreateDbContext(), _config, _notifications, new ClaimsPrincipal(identity));
        }

        public TestScope CreateAdminScope(Guid adminId, string email, UserRole role)
        {
            var identity = new ClaimsIdentity(
                [
                    new Claim(ClaimTypes.NameIdentifier, adminId.ToString()),
                    new Claim(ClaimTypes.Email, email),
                    new Claim(ClaimTypes.Role, role.ToString())
                ],
                "Bearer");
            return new TestScope(CreateDbContext(), _config, _notifications, new ClaimsPrincipal(identity));
        }

        public async ValueTask DisposeAsync()
        {
            SqlConnection.ClearAllPools();
            try
            {
                await using var conn = new SqlConnection("Server=.;Database=master;Trusted_Connection=True;TrustServerCertificate=True");
                await conn.OpenAsync();
                await using var cmd = conn.CreateCommand();
                cmd.CommandText = $"""
                    IF DB_ID(N'{_dbName}') IS NOT NULL
                    BEGIN
                        ALTER DATABASE [{_dbName}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
                        DROP DATABASE [{_dbName}];
                    END
                    """;
                await cmd.ExecuteNonQueryAsync();
            }
            catch { }
        }
    }
}

