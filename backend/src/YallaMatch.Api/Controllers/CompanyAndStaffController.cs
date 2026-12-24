using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Infrastructure.Security;
using YallaMatch.Infrastructure.Services;

namespace YallaMatch.Api.Controllers;

public sealed record CreateStaffDto(string FullName, string Email, string Password);
public sealed record EnqueueVideoDto(
    Guid MatchId,
    string Title,
    string FileName,
    string Base64Content,
    int? StartTimeSeconds = null,
    int? TrimStartSeconds = null,
    int? TrimEndSeconds = null,
    string SourceType = "ManualUpload");

[ApiController]
[Route("api")]
public sealed class CompanyAndStaffController(
    YallaMatchDbContext db,
    VideoUploadProcessor videoProcessor,
    VideoUploadQueueSignal? videoSignal = null,
    IMemoryCache? cache = null) : ControllerBase
{
    [HttpPost("company-dashboard/staff")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> CreateStaff([FromBody] CreateStaffDto req, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(req.FullName) || string.IsNullOrWhiteSpace(req.Email))
            return BadRequest(new { message = "FullName and Email are required." });

        var email = req.Email.Trim().ToLowerInvariant();
        if (await db.LoginAccounts.AnyAsync(a => a.Email.ToLower() == email, ct))
            return Conflict(new { message = "An account with this email already exists." });

        var subjectId = Guid.NewGuid();
        var password = string.IsNullOrWhiteSpace(req.Password) ? "Staff@12345" : req.Password;
        var account = new LoginAccount
        {
            Id = Guid.NewGuid(),
            SubjectId = subjectId,
            Email = email,
            PasswordHash = Passwords.Hash(password),
            Role = UserRole.Staff,
            IsActive = true
        };
        db.LoginAccounts.Add(account);
        await db.SaveChangesAsync(ct);

        return Created($"/api/company-dashboard/staff/{subjectId}", new
        {
            userId = subjectId,
            fullName = req.FullName.Trim(),
            email,
            role = nameof(UserRole.Staff),
            account.IsActive
        });
    }

    [HttpGet("company-dashboard/staff")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> ListStaff(CancellationToken ct)
    {
        var items = await db.LoginAccounts
            .AsNoTracking()
            .Where(a => a.Role == UserRole.Staff)
            .OrderBy(a => a.Email)
            .Select(a => new { userId = a.SubjectId, a.Email, a.IsActive, a.CreatedAtUtc })
            .ToListAsync(ct);
        return Ok(items);
    }

    [HttpGet("company-dashboard/overview")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> GetCompanyOverview(CancellationToken ct)
    {
        if (cache is not null && cache.TryGetValue("company-overview", out object? cached) && cached is not null)
        {
            return Ok(cached);
        }

        var payload = new
        {
            totalVenues = await db.Venues.AsNoTracking().CountAsync(ct),
            totalCourts = await db.Courts.AsNoTracking().CountAsync(ct),
            totalCustomers = await db.Customers.AsNoTracking().CountAsync(ct),
            totalReferees = await db.RefereeProfiles.AsNoTracking().CountAsync(ct),
            totalStaff = await db.LoginAccounts.AsNoTracking().CountAsync(a => a.Role == UserRole.Staff, ct),
            activeOpenMatches = await db.OpenMatches.AsNoTracking().CountAsync(m => m.Status == OpenMatchStatus.Open, ct),
            yallaMatchTournaments = await db.FriendlyTournaments.AsNoTracking().CountAsync(t => t.IsYallaMatchHosted, ct),
            totalReservations = await db.Reservations.AsNoTracking().CountAsync(ct)
        };

        cache?.Set("company-overview", payload, TimeSpan.FromSeconds(30));
        return Ok(payload);
    }

    [HttpGet("company-dashboard/courts")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> GetAllCompanyCourts(CancellationToken ct)
    {
        var courts = await db.Courts
            .AsNoTracking()
            .OrderBy(c => c.Name)
            .Select(c => new
            {
                c.Id,
                c.VenueId,
                venueName = c.Venue != null ? c.Venue.Name : "Venue",
                c.Name,
                place = c.Place,
                sportType = c.SportType.ToString(),
                c.Price,
                c.IsActive
            })
            .ToListAsync(ct);

        return Ok(courts);
    }

    [HttpGet("company-dashboard/open-matches")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> GetCompanyOpenMatches(CancellationToken ct)
    {
        var matches = await db.OpenMatches
            .AsNoTracking()
            .OrderByDescending(m => m.Date)
            .ThenBy(m => m.FromHour)
            .Select(m => new
            {
                m.Id,
                m.Title,
                m.CourtId,
                courtName = m.Court != null ? m.Court.Name : "Court",
                m.Date,
                m.FromHour,
                m.ToHour,
                m.MaxPlayers,
                m.PerPlayerPrice,
                status = m.Status.ToString(),
                isRecorded = m.IsRecorded,
                isLadiesOnly = m.IsLadiesOnly,
                players = m.Players
                    .Where(p => !p.IsWithdrawn)
                    .OrderBy(p => p.JoinedAtUtc)
                    .Select(p => new
                    {
                        p.Id,
                        p.CustomerId,
                        p.PlayerName,
                        p.PlayerPhone,
                        p.AssignedTeam,
                        p.AmountDue,
                        paymentStatus = p.PaymentStatus.ToString(),
                        p.JoinedAtUtc
                    })
                    .ToList()
            })
            .ToListAsync(ct);

        var matchIds = matches.Select(m => m.Id).ToList();
        var refLookup = await (
            from mr in db.MatchRecords.AsNoTracking()
            join rp in db.RefereeProfiles.AsNoTracking() on mr.RefereeUserId equals rp.SubjectId into rps
            from rp in rps.DefaultIfEmpty()
            where mr.OpenMatchId != null && matchIds.Contains(mr.OpenMatchId.Value)
            select new
            {
                OpenMatchId = mr.OpenMatchId!.Value,
                mr.RefereeUserId,
                RefereeName = rp != null ? rp.FullName : null,
                RefereeEmail = rp != null ? rp.Email : null,
                RefereeArea = rp != null ? rp.Area : mr.Area
            })
            .ToDictionaryAsync(x => x.OpenMatchId, ct);

        var result = matches.Select(m =>
        {
            refLookup.TryGetValue(m.Id, out var r);
            return new
            {
                m.Id,
                m.Title,
                m.CourtId,
                m.courtName,
                m.Date,
                m.FromHour,
                m.ToHour,
                m.MaxPlayers,
                joinedCount = m.players.Count,
                m.PerPlayerPrice,
                m.status,
                m.isRecorded,
                m.isLadiesOnly,
                referee = r?.RefereeUserId is null ? null : new
                {
                    userId = r.RefereeUserId,
                    fullName = r.RefereeName,
                    email = r.RefereeEmail,
                    area = r.RefereeArea
                },
                m.players
            };
        });

        return Ok(result);
    }

    public sealed record SetLadiesOnlyRequest(bool IsLadiesOnly);

    [HttpPut("open-matches/{id:guid}/ladies-only")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> SetOpenMatchLadiesOnly(Guid id, [FromBody] SetLadiesOnlyRequest req, CancellationToken ct)
    {
        var match = await db.OpenMatches.FirstOrDefaultAsync(m => m.Id == id, ct);
        if (match is null) return NotFound(new { message = "Open match not found." });

        match.IsLadiesOnly = req.IsLadiesOnly;
        match.Version++;
        await db.SaveChangesAsync(ct);

        return Ok(new { match.Id, isLadiesOnly = match.IsLadiesOnly });
    }

    public sealed record AssignOpenMatchRefereeRequest(Guid? RefereeUserId);

    [HttpPut("company-dashboard/open-matches/{openMatchId:guid}/assign-referee")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> AssignOpenMatchReferee(Guid openMatchId, [FromBody] AssignOpenMatchRefereeRequest req, CancellationToken ct)
    {
        var openMatch = await db.OpenMatches
            .Include(m => m.Court)
            .ThenInclude(c => c.Venue)
            .FirstOrDefaultAsync(m => m.Id == openMatchId, ct);
        if (openMatch is null) return NotFound(new { message = "Open match not found." });

        RefereeProfile? referee = null;
        if (req.RefereeUserId.HasValue && req.RefereeUserId.Value != Guid.Empty)
        {
            referee = await db.RefereeProfiles
                .AsNoTracking()
                .FirstOrDefaultAsync(r => r.SubjectId == req.RefereeUserId.Value && r.IsActive, ct);
            if (referee is null)
                return NotFound(new { message = "Active referee not found." });
        }

        var matchRecord = await db.MatchRecords.FirstOrDefaultAsync(mr => mr.OpenMatchId == openMatchId, ct);
        if (matchRecord is null)
        {
            var area = !string.IsNullOrWhiteSpace(openMatch.Court?.Venue?.Place)
                ? openMatch.Court!.Venue!.Place!
                : (openMatch.Court?.Place ?? "General");
            matchRecord = new MatchRecord
            {
                Id = Guid.NewGuid(),
                OpenMatchId = openMatch.Id,
                VenueId = openMatch.VenueId,
                CourtId = openMatch.CourtId,
                Area = area,
                Date = openMatch.Date,
                FromHour = openMatch.FromHour,
                ToHour = openMatch.ToHour,
                RefereeUserId = referee?.SubjectId,
                Status = MatchRecordStatus.Scheduled,
                CreatedAtUtc = DateTimeOffset.UtcNow
            };
            db.MatchRecords.Add(matchRecord);
        }
        else
        {
            matchRecord.RefereeUserId = referee?.SubjectId;
        }

        if (referee is not null)
        {
            db.AppNotifications.Add(new AppNotification
            {
                RecipientUserId = referee.SubjectId,
                Type = "REFEREE_ASSIGNED",
                Title = "New Match Assigned",
                Body = $"You were assigned to {openMatch.Court?.Name ?? "Court"} on {openMatch.Date} ({openMatch.FromHour}:00 - {openMatch.ToHour + 1}:00).",
                ReferenceId = matchRecord.Id.ToString(),
                CreatedAtUtc = DateTimeOffset.UtcNow
            });
        }

        await db.SaveChangesAsync(ct);

        return Ok(new
        {
            openMatchId = openMatch.Id,
            referee = referee is null ? null : new
            {
                userId = referee.SubjectId,
                fullName = referee.FullName,
                email = referee.Email,
                area = referee.Area
            }
        });
    }

    [HttpDelete("company-dashboard/open-matches/purge-all")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> PurgeAllOpenPlay(CancellationToken ct)
    {
        var openMatchRecords = await db.MatchRecords
            .Where(r => r.OpenMatchId != null)
            .ToListAsync(ct);
        if (openMatchRecords.Count > 0)
        {
            db.MatchRecords.RemoveRange(openMatchRecords);
        }

        var openMatchSlots = await db.CourtSlotUnits
            .Where(u => u.AllocationType == "OpenMatch")
            .ToListAsync(ct);
        if (openMatchSlots.Count > 0)
        {
            db.CourtSlotUnits.RemoveRange(openMatchSlots);
        }

        var players = await db.OpenMatchPlayers.ToListAsync(ct);
        if (players.Count > 0)
        {
            db.OpenMatchPlayers.RemoveRange(players);
        }

        var matches = await db.OpenMatches.ToListAsync(ct);
        var deletedCount = matches.Count;
        if (matches.Count > 0)
        {
            db.OpenMatches.RemoveRange(matches);
        }

        var templates = await db.OpenMatchTemplates.Where(t => t.IsEnabled).ToListAsync(ct);
        foreach (var tpl in templates)
        {
            tpl.IsEnabled = false;
            tpl.UpdatedAtUtc = DateTimeOffset.UtcNow;
        }

        await db.SaveChangesAsync(ct);
        cache?.Remove("company-overview");

        return Ok(new
        {
            deletedOpenMatches = deletedCount,
            deletedPlayers = players.Count,
            releasedSlots = openMatchSlots.Count,
            disabledTemplates = templates.Count
        });
    }

    [HttpGet("app-version")]
    [AllowAnonymous]
    public IActionResult GetAppVersion([FromServices] IConfiguration config)
    {
        return Ok(new
        {
            latestVersion = config["AppVersion:LatestVersion"] ?? "1.0.0",
            minSupportedVersion = config["AppVersion:MinSupportedVersion"] ?? "1.0.0",
            downloadUrl = config["AppVersion:DownloadUrl"] ?? "https://github.com/Kareem273/caps/releases/latest",
            releaseNotes = config["AppVersion:ReleaseNotes"] ?? "Performance improvements and new features.",
            forceUpdate = bool.TryParse(config["AppVersion:ForceUpdate"], out var fu) && fu
        });
    }

    [HttpPost("staff/videos/upload")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> EnqueueVideo([FromBody] EnqueueVideoDto req, CancellationToken ct)
    {
        if (!await db.MatchRecords.AnyAsync(m => m.Id == req.MatchId, ct))
            return NotFound(new { message = "MatchRecord not found." });

        byte[] bytes;
        try { bytes = Convert.FromBase64String(req.Base64Content); }
        catch { return BadRequest(new { message = "Invalid base64 video content." }); }

        var jobId = Guid.NewGuid();
        var path = await videoProcessor.SaveTempVideoAsync(jobId, req.FileName, bytes, ct);
        var callerId = GetCallerSubjectId();

        var job = new VideoUploadJob
        {
            Id = jobId,
            MatchId = req.MatchId,
            SourceType = req.SourceType,
            LocalFilePath = path,
            Title = req.Title.Trim(),
            StartTimeSeconds = req.StartTimeSeconds,
            TrimStartSeconds = req.TrimStartSeconds,
            TrimEndSeconds = req.TrimEndSeconds,
            Status = VideoJobStatus.Queued,
            UploadedByUserId = callerId
        };

        db.VideoUploadJobs.Add(job);
        db.AuditLogs.Add(new AuditLog
        {
            AdminEmail = callerId.ToString(),
            AdminRole = User.IsInRole(nameof(UserRole.SuperAdmin)) ? nameof(UserRole.SuperAdmin) : nameof(UserRole.Staff),
            Action = "VideoUploadQueued",
            Details = $"Queued {job.Title} for match {job.MatchId}",
            Category = "Video",
            Timestamp = DateTimeOffset.UtcNow
        });
        await db.SaveChangesAsync(ct);
        videoSignal?.Notify();

        return Accepted($"/api/staff/videos/jobs/{job.Id}", new
        {
            jobId = job.Id,
            job.MatchId,
            job.Title,
            status = job.Status.ToString()
        });
    }

    [HttpGet("staff/videos/jobs")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> ListVideoJobs([FromQuery] Guid? matchId = null, CancellationToken ct = default)
    {
        var q = db.VideoUploadJobs.AsNoTracking();
        if (matchId is not null) q = q.Where(j => j.MatchId == matchId.Value);

        var items = await q.OrderByDescending(j => j.CreatedAtUtc).Select(j => new
        {
            jobId = j.Id,
            j.MatchId,
            j.SourceType,
            j.Title,
            status = j.Status.ToString(),
            j.YoutubeUrl,
            j.ErrorMessage,
            j.CreatedAtUtc,
            j.CompletedAtUtc
        }).ToListAsync(ct);

        return Ok(items);
    }

    [HttpGet("staff/analytics/overview")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> GetCourtAnalytics(
        [FromQuery] string? fromDate = null,
        [FromQuery] string? toDate = null,
        CancellationToken ct = default)
    {
        var today = DateOnly.FromDateTime(DateTime.UtcNow);
        var from = DateOnly.TryParse(fromDate, out var f) ? f : today.AddDays(-30);
        var to = DateOnly.TryParse(toDate, out var t) ? t : today.AddDays(7);
        var fromStr = from.ToString("yyyy-MM-dd");
        var toStr = to.ToString("yyyy-MM-dd");
        var cacheKey = $"staff-analytics:{fromStr}:{toStr}";
        if (cache is not null && cache.TryGetValue(cacheKey, out object? cached) && cached is not null)
        {
            return Ok(cached);
        }

        var days = Math.Max(1, to.DayNumber - from.DayNumber + 1);

        var courts = await db.Courts
            .AsNoTracking()
            .Select(c => new { c.Id, c.Name, VenueName = c.Venue != null ? c.Venue.Name : "Venue" })
            .ToListAsync(ct);

        var reservations = await db.Reservations
            .AsNoTracking()
            .Where(r => (r.Status == ReservationStatus.Confirmed || r.Status == ReservationStatus.CheckedIn)
                && string.Compare(r.Date, fromStr) >= 0 && string.Compare(r.Date, toStr) <= 0)
            .Select(r => new { r.CourtId, r.FromHour, r.ToHour, r.Price, r.CustomerId })
            .ToListAsync(ct);

        // Project only scalar fields so base64 ScreenshotPath blobs are never loaded into memory.
        var openMatches = await db.OpenMatches
            .AsNoTracking()
            .Where(m => string.Compare(m.Date, fromStr) >= 0 && string.Compare(m.Date, toStr) <= 0)
            .Select(m => new
            {
                m.CourtId,
                m.FromHour,
                m.ToHour,
                m.MaxPlayers,
                m.PerPlayerPrice,
                m.Status,
                Players = m.Players
                    .Where(p => !p.IsWithdrawn)
                    .Select(p => new { p.CustomerId, p.PaymentStatus })
                    .ToList()
            })
            .ToListAsync(ct);

        var courtStats = courts.Select(c =>
        {
            var resHours = reservations.Where(r => r.CourtId == c.Id).Sum(r => Math.Max(1, r.ToHour - r.FromHour + 1));
            var bookedHours = resHours;
            var resRev = reservations.Where(r => r.CourtId == c.Id).Sum(r => r.Price);
            var openRev = openMatches.Where(m => m.CourtId == c.Id)
                .Sum(m => m.Players.Count(p => p.PaymentStatus == PaymentStatus.Approved) * m.PerPlayerPrice);
            var occupancy = Math.Round((double)bookedHours / (days * 16) * 100.0, 1);

            return new
            {
                courtId = c.Id,
                venueName = c.VenueName,
                courtName = c.Name,
                bookedHours,
                revenueEgp = resRev + openRev,
                occupancyPercent = occupancy
            };
        }).ToList();

        var totalOpen = openMatches.Count;
        var cancelledOpen = openMatches.Count(m => m.Status == OpenMatchStatus.Cancelled);
        var openCancelRate = totalOpen > 0 ? Math.Round((double)cancelledOpen / totalOpen * 100.0, 1) : 0.0;
        var activeOpen = openMatches.Where(m => m.Status != OpenMatchStatus.Cancelled).ToList();
        var maxSeats = activeOpen.Sum(m => m.MaxPlayers);
        var filledSeats = activeOpen.Sum(m => m.Players.Count);
        var openFillRate = maxSeats > 0 ? Math.Round((double)filledSeats / maxSeats * 100.0, 1) : 0.0;

        var participation = new Dictionary<Guid, int>();
        foreach (var r in reservations.Where(r => r.CustomerId != null))
            participation[r.CustomerId!.Value] = participation.GetValueOrDefault(r.CustomerId.Value, 0) + 1;
        foreach (var m in openMatches)
            foreach (var p in m.Players.Where(p => p.CustomerId != null))
                participation[p.CustomerId!.Value] = participation.GetValueOrDefault(p.CustomerId.Value, 0) + 1;

        var payload = new
        {
            fromDate = fromStr,
            toDate = toStr,
            totalBookedHours = courtStats.Sum(c => c.bookedHours),
            totalRevenueEgp = courtStats.Sum(c => c.revenueEgp),
            openMatchFillRatePercent = openFillRate,
            openMatchCancellationRatePercent = openCancelRate,
            activePlayers = participation.Count,
            returningPlayers = participation.Count(kv => kv.Value >= 2),
            courts = courtStats
        };

        cache?.Set(cacheKey, payload, TimeSpan.FromSeconds(30));
        return Ok(payload);
    }

    private Guid GetCallerSubjectId()
    {
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.TryParse(raw, out var id) ? id : Guid.Empty;
    }
}
