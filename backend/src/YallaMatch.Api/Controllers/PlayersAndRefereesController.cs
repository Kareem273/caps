using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Infrastructure.Security;
using YallaMatch.Infrastructure.Services;

namespace YallaMatch.Api.Controllers;

public sealed record CreateRefereeDto(string FullName, string Email, string Password, string Area);
public sealed record CreateMatchRecordDto(Guid CourtId, string Date, int FromHour, int ToHour, Guid? ReservationId = null, Guid? OpenMatchId = null);
public sealed record MatchPlayerInputDto(Guid? CustomerId, string? GuestName, string Team, int Goals, int Assists);
public sealed record RecordMatchResultDto(string WinningTeam, List<MatchPlayerInputDto> Players);
public sealed record AddMatchVideoDto(string YoutubeUrl, string Title, int? StartTimeSeconds);

[ApiController]
[Route("api")]
public sealed class PlayersAndRefereesController(YallaMatchDbContext db) : ControllerBase
{
    [HttpGet("players/{customerId:guid}/profile")]
    public async Task<IActionResult> GetPlayerProfile(Guid customerId, CancellationToken ct)
    {
        var customer = await db.Customers.AsNoTracking().FirstOrDefaultAsync(c => c.Id == customerId, ct);
        if (customer is null) return NotFound(new { message = "Player not found." });

        var finishedRows = await db.MatchPlayerStats
            .AsNoTracking()
            .Include(p => p.Match)
            .ThenInclude(m => m.Court)
            .Include(p => p.Match)
            .ThenInclude(m => m.Video)
            .Where(p => p.CustomerId == customerId && p.Match.Status == MatchRecordStatus.Finished)
            .OrderByDescending(p => p.Match.Date)
            .ThenByDescending(p => p.Match.FromHour)
            .ToListAsync(ct);

        var totalMatches = finishedRows.Count;
        var totalGoals = finishedRows.Sum(x => x.Goals);
        var totalAssists = finishedRows.Sum(x => x.Assists);
        var wins = finishedRows.Count(x => x.IsWinner);
        var losses = finishedRows.Count(x => !x.IsWinner && !string.Equals(x.Match.WinningTeam, "Draw", StringComparison.OrdinalIgnoreCase));
        var winRate = totalMatches > 0 ? Math.Round((double)wins / totalMatches * 100.0, 1) : 0.0;

        var recent = finishedRows.Take(5).Select(x => new
        {
            matchId = x.MatchId,
            courtName = x.Match.Court?.Name ?? "Court",
            area = x.Match.Area,
            date = x.Match.Date,
            fromHour = x.Match.FromHour,
            toHour = x.Match.ToHour,
            winningTeam = x.Match.WinningTeam,
            goals = x.Goals,
            assists = x.Assists,
            isWinner = x.IsWinner,
            video = x.Match.Video is null ? null : new
            {
                id = x.Match.Video.Id,
                youtubeUrl = x.Match.Video.YoutubeUrl,
                title = x.Match.Video.Title,
                startTimeSeconds = x.Match.Video.StartTimeSeconds
            }
        });

        return Ok(new
        {
            userId = customer.Id,
            fullName = customer.Name ?? customer.Email ?? "Player",
            totalMatches,
            totalGoals,
            totalAssists,
            wins,
            losses,
            winRate,
            recentMatches = recent
        });
    }

    [HttpGet("players/{customerId:guid}/matches")]
    public async Task<IActionResult> GetPlayerMatches(Guid customerId, [FromQuery] int page = 1, [FromQuery] int pageSize = 20, CancellationToken ct = default)
    {
        if (page < 1) page = 1;
        if (pageSize is < 1 or > 50) pageSize = 20;

        var query = db.MatchPlayerStats
            .AsNoTracking()
            .Include(p => p.Match).ThenInclude(m => m.Court)
            .Include(p => p.Match).ThenInclude(m => m.Video)
            .Where(p => p.CustomerId == customerId)
            .OrderByDescending(p => p.Match.Date)
            .ThenByDescending(p => p.Match.FromHour);

        var totalCount = await query.CountAsync(ct);
        var items = await query.Skip((page - 1) * pageSize).Take(pageSize).Select(x => new
        {
            matchId = x.MatchId,
            courtName = x.Match.Court != null ? x.Match.Court.Name : "Court",
            area = x.Match.Area,
            date = x.Match.Date,
            fromHour = x.Match.FromHour,
            toHour = x.Match.ToHour,
            status = x.Match.Status.ToString(),
            winningTeam = x.Match.WinningTeam,
            goals = x.Goals,
            assists = x.Assists,
            isWinner = x.IsWinner,
            video = x.Match.Video == null ? null : new
            {
                id = x.Match.Video.Id,
                youtubeUrl = x.Match.Video.YoutubeUrl,
                title = x.Match.Video.Title,
                startTimeSeconds = x.Match.Video.StartTimeSeconds
            }
        }).ToListAsync(ct);

        return Ok(new { items, page, pageSize, totalCount });
    }

    [HttpPost("referees")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> CreateReferee([FromBody] CreateRefereeDto req, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(req.FullName) || string.IsNullOrWhiteSpace(req.Email) || string.IsNullOrWhiteSpace(req.Area))
            return BadRequest(new { message = "FullName, Email, and Area are required." });

        var email = req.Email.Trim().ToLowerInvariant();
        if (await db.LoginAccounts.AnyAsync(a => a.Email.ToLower() == email, ct))
            return Conflict(new { message = "An account with this email already exists." });

        var subjectId = Guid.NewGuid();
        var password = string.IsNullOrWhiteSpace(req.Password) ? "Ref@12345" : req.Password;

        db.LoginAccounts.Add(new LoginAccount
        {
            Id = Guid.NewGuid(),
            SubjectId = subjectId,
            Email = email,
            PasswordHash = Passwords.Hash(password),
            Role = UserRole.Referee,
            IsActive = true
        });

        var profile = new RefereeProfile
        {
            Id = Guid.NewGuid(),
            SubjectId = subjectId,
            FullName = req.FullName.Trim(),
            Email = email,
            Area = req.Area.Trim(),
            IsActive = true
        };
        db.RefereeProfiles.Add(profile);
        await db.SaveChangesAsync(ct);

        return Created($"/api/referees/{profile.SubjectId}", new
        {
            userId = profile.SubjectId,
            profile.FullName,
            profile.Email,
            profile.Area,
            profile.IsActive
        });
    }

    [HttpGet("referees")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> ListReferees([FromQuery] string? area = null, CancellationToken ct = default)
    {
        var q = db.RefereeProfiles.AsNoTracking();
        if (!string.IsNullOrWhiteSpace(area))
        {
            var norm = area.Trim().ToLowerInvariant();
            q = q.Where(r => r.Area.ToLower() == norm);
        }

        var items = await q.OrderBy(r => r.Area).ThenBy(r => r.FullName).Select(r => new
        {
            userId = r.SubjectId,
            r.FullName,
            r.Email,
            r.Area,
            r.IsActive
        }).ToListAsync(ct);

        return Ok(items);
    }

    [HttpPost("matches")]
    [Authorize]
    public async Task<IActionResult> CreateMatchAndAutoAssign([FromBody] CreateMatchRecordDto req, CancellationToken ct)
    {
        var court = await db.Courts.Include(c => c.Venue).FirstOrDefaultAsync(c => c.Id == req.CourtId, ct);
        if (court is null) return NotFound(new { message = "Court not found." });

        var area = !string.IsNullOrWhiteSpace(court.Venue?.Place) ? court.Venue!.Place! : court.Place;
        if (string.IsNullOrWhiteSpace(area)) area = "General";

        var refereeId = await RefereeAssignmentHelper.FindBestAvailableRefereeIdAsync(
            db, area, req.Date, req.FromHour, req.ToHour, ct);

        var match = new MatchRecord
        {
            Id = Guid.NewGuid(),
            CourtId = court.Id,
            VenueId = court.VenueId,
            ReservationId = req.ReservationId,
            OpenMatchId = req.OpenMatchId,
            Area = area,
            Date = req.Date,
            FromHour = req.FromHour,
            ToHour = req.ToHour,
            RefereeUserId = refereeId,
            Status = MatchRecordStatus.Scheduled
        };

        db.MatchRecords.Add(match);

        if (refereeId.HasValue)
        {
            db.AppNotifications.Add(new AppNotification
            {
                RecipientUserId = refereeId.Value,
                Type = "REFEREE_ASSIGNED",
                Title = "New Match Assigned",
                Body = $"You were assigned to {court.Name} on {req.Date} ({req.FromHour}:00 - {req.ToHour}:00).",
                ReferenceId = match.Id.ToString(),
                CreatedAtUtc = DateTimeOffset.UtcNow
            });
        }

        await db.SaveChangesAsync(ct);

        return Created($"/api/matches/{match.Id}", new
        {
            matchId = match.Id,
            match.CourtId,
            match.Area,
            match.Date,
            match.FromHour,
            match.ToHour,
            match.RefereeUserId,
            status = match.Status.ToString()
        });
    }

    [HttpGet("referee/matches")]
    [Authorize(Roles = $"{nameof(UserRole.Referee)},{nameof(UserRole.SuperAdmin)}")]
    public async Task<IActionResult> GetAssignedMatches(CancellationToken ct)
    {
        var userId = GetCallerSubjectId();
        var items = await db.MatchRecords
            .AsNoTracking()
            .Include(m => m.Court)
            .Include(m => m.Video)
            .Include(m => m.Players)
            .Where(m => m.RefereeUserId == userId)
            .OrderByDescending(m => m.Date)
            .ThenByDescending(m => m.FromHour)
            .Select(m => new
            {
                matchId = m.Id,
                courtName = m.Court != null ? m.Court.Name : "Court",
                m.Area,
                m.Date,
                m.FromHour,
                m.ToHour,
                status = m.Status.ToString(),
                m.WinningTeam,
                video = m.Video == null ? null : new { m.Video.Id, m.Video.YoutubeUrl, m.Video.Title, m.Video.StartTimeSeconds }
            })
            .ToListAsync(ct);

        return Ok(items);
    }

    [HttpGet("referee/available-matches")]
    [Authorize(Roles = $"{nameof(UserRole.Referee)},{nameof(UserRole.SuperAdmin)}")]
    public async Task<IActionResult> GetAvailableMatchesForReferee(CancellationToken ct)
    {
        var items = await db.MatchRecords
            .AsNoTracking()
            .Include(m => m.Court)
            .Where(m => m.RefereeUserId == null && m.Status == MatchRecordStatus.Scheduled)
            .OrderBy(m => m.Date)
            .ThenBy(m => m.FromHour)
            .Select(m => new
            {
                matchId = m.Id,
                courtName = m.Court != null ? m.Court.Name : "Court",
                m.Area,
                m.Date,
                m.FromHour,
                m.ToHour,
                isOpenMatch = m.OpenMatchId != null,
                status = m.Status.ToString()
            })
            .ToListAsync(ct);

        return Ok(items);
    }

    [HttpPost("referee/matches/{matchId:guid}/claim")]
    [Authorize(Roles = $"{nameof(UserRole.Referee)},{nameof(UserRole.SuperAdmin)}")]
    public async Task<IActionResult> ClaimMatch(Guid matchId, CancellationToken ct)
    {
        var userId = GetCallerSubjectId();
        var match = await db.MatchRecords.FirstOrDefaultAsync(m => m.Id == matchId, ct);
        if (match is null) return NotFound(new { message = "Match not found." });
        if (match.Status != MatchRecordStatus.Scheduled)
            return BadRequest(new { message = "Only scheduled matches can be claimed." });
        if (match.RefereeUserId.HasValue && match.RefereeUserId != userId)
            return Conflict(new { message = "This match was already claimed by another referee." });

        match.RefereeUserId = userId;
        await db.SaveChangesAsync(ct);
        return Ok(new { matchId = match.Id, status = "Claimed" });
    }

    [HttpPost("referee/matches/{matchId:guid}/finish")]
    [Authorize(Roles = $"{nameof(UserRole.Referee)},{nameof(UserRole.SuperAdmin)}")]
    public async Task<IActionResult> FinishMatch(Guid matchId, CancellationToken ct)
    {
        var match = await db.MatchRecords.FirstOrDefaultAsync(m => m.Id == matchId, ct);
        if (match is null) return NotFound();
        if (!IsAssignedRefereeOrSuperAdmin(match)) return Forbid();

        match.Status = MatchRecordStatus.Finished;
        match.FinishedAtUtc = DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(ct);

        return Ok(new { matchId = match.Id, status = match.Status.ToString() });
    }

    [HttpPost("referee/matches/{matchId:guid}/result")]
    [HttpPut("referee/matches/{matchId:guid}/result")]
    [Authorize(Roles = $"{nameof(UserRole.Referee)},{nameof(UserRole.SuperAdmin)}")]
    public async Task<IActionResult> RecordOrUpdateResult(Guid matchId, [FromBody] RecordMatchResultDto req, CancellationToken ct)
    {
        var match = await db.MatchRecords.Include(m => m.Players).FirstOrDefaultAsync(m => m.Id == matchId, ct);
        if (match is null) return NotFound();
        if (!IsAssignedRefereeOrSuperAdmin(match)) return Forbid();

        if (match.Status != MatchRecordStatus.Finished)
            return BadRequest(new { message = "A result cannot be recorded for a match that has not finished." });

        if (req.WinningTeam is not ("TeamA" or "TeamB" or "Draw"))
            return BadRequest(new { message = "WinningTeam must be TeamA, TeamB, or Draw." });

        if (req.Players.Any(p => p.Goals < 0 || p.Assists < 0))
            return BadRequest(new { message = "Goals and assists must be >= 0." });

        db.MatchPlayerStats.RemoveRange(match.Players);
        foreach (var p in req.Players)
        {
            db.MatchPlayerStats.Add(new MatchPlayerStat
            {
                Id = Guid.NewGuid(),
                MatchId = match.Id,
                CustomerId = p.CustomerId,
                GuestName = string.IsNullOrWhiteSpace(p.GuestName) ? null : p.GuestName.Trim(),
                Team = p.Team,
                Goals = p.Goals,
                Assists = p.Assists,
                IsWinner = string.Equals(p.Team, req.WinningTeam, StringComparison.OrdinalIgnoreCase)
            });
        }

        match.WinningTeam = req.WinningTeam;
        match.RecordedByUserId = GetCallerSubjectId();
        await db.SaveChangesAsync(ct);

        return Ok(new { matchId = match.Id, match.WinningTeam, playerCount = req.Players.Count });
    }

    [HttpPost("referee/matches/{matchId:guid}/video")]
    [Authorize(Roles = $"{nameof(UserRole.Referee)},{nameof(UserRole.SuperAdmin)}")]
    public async Task<IActionResult> AddVideo(Guid matchId, [FromBody] AddMatchVideoDto req, CancellationToken ct)
    {
        var match = await db.MatchRecords.Include(m => m.Video).FirstOrDefaultAsync(m => m.Id == matchId, ct);
        if (match is null) return NotFound();
        if (!IsAssignedRefereeOrSuperAdmin(match)) return Forbid();

        if (!MatchVideo.IsValidYoutubeUrl(req.YoutubeUrl))
            return BadRequest(new { message = "Video link must be from youtube.com or youtu.be." });

        if (match.Video is not null) db.MatchVideos.Remove(match.Video);

        var video = new MatchVideo
        {
            Id = Guid.NewGuid(),
            MatchId = match.Id,
            YoutubeUrl = req.YoutubeUrl.Trim(),
            Title = string.IsNullOrWhiteSpace(req.Title) ? "Match Highlights" : req.Title.Trim(),
            StartTimeSeconds = req.StartTimeSeconds,
            AddedByUserId = GetCallerSubjectId()
        };
        db.MatchVideos.Add(video);
        await db.SaveChangesAsync(ct);

        return Ok(new { video.Id, video.YoutubeUrl, video.Title, video.StartTimeSeconds });
    }

    private Guid GetCallerSubjectId()
    {
        var raw = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.TryParse(raw, out var id) ? id : Guid.Empty;
    }

    private bool IsAssignedRefereeOrSuperAdmin(MatchRecord match)
    {
        if (User.IsInRole(nameof(UserRole.SuperAdmin))) return true;
        return User.IsInRole(nameof(UserRole.Referee)) && match.RefereeUserId == GetCallerSubjectId();
    }
}
