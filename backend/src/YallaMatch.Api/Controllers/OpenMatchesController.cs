using System.Data;
using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Contracts;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Infrastructure.Security;

namespace YallaMatch.Api.Controllers;

[ApiController]
[Route("api/open-matches")]
public sealed class OpenMatchesController(
    YallaMatchDbContext db,
    ICourtSlotLockService slotLocks,
    INotificationService notifications) : ControllerBase
{
    private static readonly TimeSpan CairoOffset = TimeSpan.FromHours(2);

    [HttpGet]
    [EnableRateLimiting("customer-read")]
    public async Task<IActionResult> GetOpenMatches([FromQuery] string? sportType = null)
    {
        CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId);
        await EnforceDeadlinesAsync();

        var query = db.OpenMatches
            .AsNoTracking()
            .Where(m => m.Status != OpenMatchStatus.Cancelled && m.SportType == CourtSportType.Football)
            .AsQueryable();

        if (!string.IsNullOrWhiteSpace(sportType) &&
            !sportType.Equals("All", StringComparison.OrdinalIgnoreCase) &&
            Enum.TryParse<CourtSportType>(sportType, ignoreCase: true, out var parsedSport))
        {
            query = query.Where(m => m.SportType == parsedSport);
        }

        var rows = await query
            .OrderByDescending(m => m.CreatedAtUtc)
            .Select(m => new
            {
                m.Id,
                m.CourtId,
                CourtName = m.Court.Name,
                CourtPlace = m.Court.Place,
                CourtPaymentPhone = m.Court.PaymentPhone,
                m.Title,
                SportType = m.SportType.ToString(),
                m.Date,
                m.FromHour,
                m.ToHour,
                m.CourtBookingPrice,
                m.PerPlayerPrice,
                m.MaxPlayers,
                Status = m.Status.ToString(),
                m.FillDeadlineUtc,
                m.FilledAtUtc,
                m.CancellationReason,
                m.CreatedAtUtc,
                m.IsRecorded,
                m.IsLadiesOnly,
                Players = m.Players
                    .Where(p => !p.IsWithdrawn)
                    .OrderBy(p => p.JoinedAtUtc)
                    .Select(p => new
                    {
                        p.Id,
                        p.OpenMatchId,
                        p.CustomerId,
                        p.CustomerSessionId,
                        p.PlayerName,
                        p.PlayerPhone,
                        p.AmountDue,
                        PaymentStatus = p.PaymentStatus.ToString(),
                        HasScreenshot = p.ScreenshotPath != null && p.ScreenshotPath != "",
                        p.QrToken,
                        p.TrackingCode,
                        p.RejectionReason,
                        p.NotifiedForPaymentAtUtc,
                        p.JoinedAtUtc,
                        p.AssignedTeam
                    })
                    .ToList()
            })
            .ToListAsync();

        var matchIds = rows.Select(r => r.Id).ToList();
        var refLookup = await (
            from mr in db.MatchRecords.AsNoTracking()
            join rp in db.RefereeProfiles.AsNoTracking() on mr.RefereeUserId equals rp.SubjectId
            where mr.OpenMatchId != null && matchIds.Contains(mr.OpenMatchId.Value)
            select new { OpenMatchId = mr.OpenMatchId!.Value, rp.FullName, rp.Area }
        ).ToDictionaryAsync(x => x.OpenMatchId, x => new { x.FullName, x.Area });

        var dtos = rows.Select(m =>
        {
            refLookup.TryGetValue(m.Id, out var refInfo);

            var playerDtos = m.Players.Select(p => new OpenMatchPlayerDto(
                p.Id,
                p.OpenMatchId,
                p.PlayerName,
                p.PlayerPhone,
                p.AmountDue,
                p.PaymentStatus,
                p.HasScreenshot,
                null,
                p.QrToken,
                p.TrackingCode,
                p.RejectionReason,
                p.NotifiedForPaymentAtUtc,
                p.JoinedAtUtc,
                p.AssignedTeam,
                p.CustomerId)).ToList();

            var myPlayerRow = m.Players.FirstOrDefault(p =>
                (customerId != null && p.CustomerId == customerId) ||
                (!string.IsNullOrEmpty(sessionHash) && p.CustomerSessionId == sessionHash));

            var myPlayerDto = myPlayerRow is null
                ? null
                : playerDtos.FirstOrDefault(d => d.Id == myPlayerRow.Id);

            return new OpenMatchDto(
                m.Id,
                m.CourtId,
                m.CourtName,
                m.CourtPlace,
                m.CourtPaymentPhone,
                m.Title,
                m.SportType,
                m.Date,
                m.FromHour,
                m.ToHour,
                m.CourtBookingPrice,
                m.PerPlayerPrice,
                playerDtos.Count,
                m.MaxPlayers,
                m.Status,
                m.FillDeadlineUtc,
                m.FilledAtUtc,
                m.CancellationReason,
                m.CreatedAtUtc,
                myPlayerDto,
                playerDtos,
                refInfo?.FullName,
                refInfo?.Area,
                m.IsRecorded,
                m.IsLadiesOnly);
        }).ToList();

        return Ok(dtos);
    }

    [HttpPost]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> CreateOpenMatch(CreateOpenMatchRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var title = request.Title.Trim();
        if (title.Length < 3) return BadRequest("Match title must be at least 3 characters.");
        if (request.MaxPlayers < 2 || request.MaxPlayers > 24)
            return BadRequest("Max players must be between 2 and 24.");
        if (!DateOnly.TryParseExact(request.Date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var parsedDate))
            return BadRequest("Use yyyy-MM-dd date format.");
        if (request.FromHour < 0 || request.FromHour > 23 || request.ToHour < request.FromHour || request.ToHour > 23)
            return BadRequest("Hours must be between 0 and 23.");

        Customer? customer = customerId is Guid cId
            ? await db.Customers.FirstOrDefaultAsync(c => c.Id == cId)
            : await db.Customers.FirstOrDefaultAsync(c => c.SessionId == sessionHash);

        var playerName = !string.IsNullOrWhiteSpace(request.PlayerName)
            ? request.PlayerName.Trim()
            : customer?.Name;
        var playerPhone = !string.IsNullOrWhiteSpace(request.PlayerPhone)
            ? request.PlayerPhone.Trim()
            : customer?.Phone;

        if (string.IsNullOrWhiteSpace(playerName) || string.IsNullOrWhiteSpace(playerPhone))
            return BadRequest("Player name and phone number are required.");

        var startUtc = new DateTimeOffset(parsedDate.ToDateTime(new TimeOnly(request.FromHour, 0)), CairoOffset).ToUniversalTime();
        var nowUtc = DateTimeOffset.UtcNow;
        if (startUtc <= nowUtc.AddHours(48))
            return BadRequest("Match start time must be at least 48 hours from now so solo players have time to fill the booking.");

        var fillDeadlineUtc = startUtc.AddHours(-48);

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);
        try
        {
            var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == request.CourtId && c.IsActive);
            if (court is null) return NotFound("Court not found.");

            var hours = request.ToHour - request.FromHour + 1;
            var totalBookingPrice = court.Price * hours;
            var perPlayerPrice = Math.Round(totalBookingPrice / request.MaxPlayers, 2);

            var match = new OpenMatch
            {
                VenueId = court.VenueId,
                CourtId = court.Id,
                HostCustomerId = customerId,
                HostSessionId = sessionHash,
                Title = title,
                SportType = court.SportType,
                Date = request.Date,
                FromHour = request.FromHour,
                ToHour = request.ToHour,
                CourtBookingPrice = totalBookingPrice,
                PerPlayerPrice = perPlayerPrice,
                MaxPlayers = request.MaxPlayers,
                Status = OpenMatchStatus.Open,
                FillDeadlineUtc = fillDeadlineUtc,
                CreatedAtUtc = nowUtc
            };

            await slotLocks.AcquireSlotsAsync(
                court.Id,
                request.Date,
                request.FromHour,
                request.ToHour,
                allocationType: "OpenMatch",
                ownerId: match.Id,
                holdExpiresAtUtc: null,
                broadcastStatus: "Held",
                reason: $"Open Play: {title}");

            var hostPlayer = new OpenMatchPlayer
            {
                OpenMatchId = match.Id,
                CustomerId = customer?.Id,
                CustomerSessionId = sessionHash,
                PlayerName = playerName,
                PlayerPhone = playerPhone,
                AmountDue = perPlayerPrice,
                PaymentStatus = PaymentStatus.NotUploaded,
                TrackingCode = Codes.NewTrackingCode(),
                JoinedAtUtc = nowUtc
            };
            hostPlayer.QrToken = Codes.NewQrToken(hostPlayer.Id);

            match.Players.Add(hostPlayer);
            db.OpenMatches.Add(match);
            await db.SaveChangesAsync();
            await transaction.CommitAsync();

            match.Court = court;
            return Created($"/api/open-matches/{match.Id}", match.ToDto(hostPlayer));
        }
        catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
        {
            await transaction.RollbackAsync();
            return Conflict("Selected court time is unavailable.");
        }
    }

    [HttpPost("{id:guid}/join")]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> JoinOpenMatch(Guid id, JoinOpenMatchRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        await EnforceDeadlinesAsync();

        var match = await db.OpenMatches
            .Include(m => m.Court)
            .Include(m => m.Players)
            .FirstOrDefaultAsync(m => m.Id == id);
        if (match is null) return NotFound("Open match not found.");
        if (match.Status != OpenMatchStatus.Open)
            return Conflict("This open match is no longer accepting players.");
        if (DateTimeOffset.UtcNow >= match.FillDeadlineUtc)
            return Conflict("The 48-hour fill deadline for this match has passed.");

        var existing = ResolveMyPlayer(match, sessionHash, customerId);
        if (existing is not null)
            return Ok(match.ToDto(existing));

        var activePlayers = match.Players.Where(p => !p.IsWithdrawn).ToList();
        if (activePlayers.Count >= match.MaxPlayers)
            return Conflict("This match is already full.");

        Customer? customer = customerId is Guid cId
            ? await db.Customers.FirstOrDefaultAsync(c => c.Id == cId)
            : await db.Customers.FirstOrDefaultAsync(c => c.SessionId == sessionHash);

        var playerName = !string.IsNullOrWhiteSpace(request.PlayerName)
            ? request.PlayerName.Trim()
            : customer?.Name;
        var playerPhone = !string.IsNullOrWhiteSpace(request.PlayerPhone)
            ? request.PlayerPhone.Trim()
            : customer?.Phone;

        if (string.IsNullOrWhiteSpace(playerName) || string.IsNullOrWhiteSpace(playerPhone))
            return BadRequest("Your name and phone number are required to join.");

        if (match.IsLadiesOnly)
        {
            if (customer is null || string.IsNullOrWhiteSpace(customer.Gender))
            {
                return StatusCode(StatusCodes.Status403Forbidden, new
                {
                    message = "هذا الحجز مخصص للبنات فقط (Ladies Only). يرجى تسجيل الدخول وتحديد النوع (أنثى) في حسابك أولاً."
                });
            }

            if (!string.Equals(customer.Gender, "Female", StringComparison.OrdinalIgnoreCase))
            {
                return StatusCode(StatusCodes.Status403Forbidden, new
                {
                    message = "عذراً، هذا الحجز مخصص للبنات فقط (Ladies Only) ولا يمكن لحسابات الأولاد الانضمام إليه."
                });
            }
        }

        var teamACount = match.Players.Count(p => !p.IsWithdrawn && p.AssignedTeam == "TeamA");
        var teamBCount = match.Players.Count(p => !p.IsWithdrawn && p.AssignedTeam == "TeamB");
        var assignedTeam = teamACount <= teamBCount ? "TeamA" : "TeamB";

        var nowUtc = DateTimeOffset.UtcNow;
        var player = new OpenMatchPlayer
        {
            OpenMatchId = match.Id,
            CustomerId = customer?.Id,
            CustomerSessionId = sessionHash,
            PlayerName = playerName,
            PlayerPhone = playerPhone,
            AssignedTeam = assignedTeam,
            AmountDue = match.PerPlayerPrice,
            PaymentStatus = PaymentStatus.NotUploaded,
            TrackingCode = Codes.NewTrackingCode(),
            JoinedAtUtc = nowUtc
        };
        match.Version++;
        player.QrToken = Codes.NewQrToken(player.Id);

        db.OpenMatchPlayers.Add(player);
        match.Players.Add(player);

        // If the match just reached MaxPlayers before the 48h deadline -> notify everyone to pay!
        var totalActive = activePlayers.Count + 1;
        if (totalActive >= match.MaxPlayers)
        {
            match.Status = OpenMatchStatus.ReadyForPayment;
            match.FilledAtUtc = nowUtc;
            foreach (var p in match.Players.Where(x => !x.IsWithdrawn))
            {
                p.NotifiedForPaymentAtUtc = nowUtc;
                if (!string.IsNullOrWhiteSpace(p.PlayerPhone) && !string.IsNullOrWhiteSpace(p.TrackingCode))
                {
                    _ = notifications.SendPaymentReminderAsync(p.PlayerPhone, p.TrackingCode, 24 * 60);
                }
            }
        }

        await db.SaveChangesAsync();
        return Ok(match.ToDto(player));
    }

    [HttpPost("{id:guid}/players/{playerId:guid}/payment-screenshot")]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(ImageUploads.MaxImageSizeBytes)]
    [EnableRateLimiting("uploads")]
    public async Task<IActionResult> UploadPlayerPaymentScreenshot(
        Guid id,
        Guid playerId,
        [FromForm(Name = "screenshot")] IFormFile? screenshot)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();
        if (!ImageUploads.TryValidate(screenshot, out var contentType, out _, out var validationError))
            return BadRequest(validationError);

        var player = await db.OpenMatchPlayers
            .Include(p => p.OpenMatch)
            .FirstOrDefaultAsync(p => p.Id == playerId && p.OpenMatchId == id && !p.IsWithdrawn);
        if (player is null) return NotFound("Player registration not found.");
        if (!CanAccessPlayer(player, sessionHash, customerId)) return Forbid();
        if (player.OpenMatch.Status == OpenMatchStatus.Cancelled)
            return Conflict("This match was cancelled.");
        if (player.OpenMatch.Status == OpenMatchStatus.Open)
            return Conflict("Payment opens once all players join before the 48-hour deadline.");

        byte[] imageBytes;
        await using (var memoryStream = new MemoryStream())
        {
            await screenshot!.CopyToAsync(memoryStream);
            imageBytes = memoryStream.ToArray();
        }

        player.ScreenshotPath = $"data:{contentType};base64,{Convert.ToBase64String(imageBytes)}";
        player.PaymentStatus = PaymentStatus.PendingVerification;
        player.RejectionReason = null;
        player.UploadedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync();
        return Ok(player.ToDto());
    }

    [HttpDelete("{id:guid}/players/{playerId:guid}")]
    public async Task<IActionResult> LeaveOpenMatch(Guid id, Guid playerId)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var match = await db.OpenMatches
            .Include(m => m.Players)
            .FirstOrDefaultAsync(m => m.Id == id);
        if (match is null) return NotFound();

        var player = match.Players.FirstOrDefault(p => p.Id == playerId && !p.IsWithdrawn);
        if (player is null) return NotFound();
        if (!CanAccessPlayer(player, sessionHash, customerId)) return Forbid();
        if (player.PaymentStatus == PaymentStatus.Approved)
            return Conflict("Approved payments cannot be withdrawn directly; contact the venue.");

        player.IsWithdrawn = true;
        if (match.Status == OpenMatchStatus.ReadyForPayment)
        {
            match.Status = OpenMatchStatus.Open;
            match.FilledAtUtc = null;
        }

        await db.SaveChangesAsync();
        return NoContent();
    }

    private async Task EnforceDeadlinesAsync()
    {
        var nowUtc = DateTimeOffset.UtcNow;
        var hasDue = await db.OpenMatches.AnyAsync(m =>
            m.Status == OpenMatchStatus.Open &&
            m.FillDeadlineUtc > DateTimeOffset.MinValue &&
            m.FillDeadlineUtc <= nowUtc);
        if (!hasDue) return;

        var candidates = await db.OpenMatches
            .Include(m => m.Players)
            .Where(m =>
                m.Status == OpenMatchStatus.Open &&
                m.FillDeadlineUtc > DateTimeOffset.MinValue &&
                m.FillDeadlineUtc <= nowUtc)
            .ToListAsync();

        var changed = false;
        foreach (var match in candidates)
        {
            var activeCount = match.Players.Count(p => !p.IsWithdrawn);
            if (activeCount < match.MaxPlayers)
            {
                match.Status = OpenMatchStatus.Cancelled;
                match.CancellationReason = "Cancelled: minimum players not reached 48h before match.";
                await slotLocks.ReleaseSlotsAsync(
                    match.Id,
                    match.CourtId,
                    match.Date,
                    match.FromHour,
                    match.ToHour,
                    match.CancellationReason);
                changed = true;
            }
            else
            {
                match.Status = OpenMatchStatus.ReadyForPayment;
                match.FilledAtUtc = nowUtc;
                foreach (var p in match.Players.Where(x => !x.IsWithdrawn))
                {
                    p.NotifiedForPaymentAtUtc ??= nowUtc;
                }
                changed = true;
            }
        }

        if (changed)
        {
            await db.SaveChangesAsync();
        }
    }

    private static OpenMatchPlayer? ResolveMyPlayer(OpenMatch match, string sessionHash, Guid? customerId) =>
        match.Players.FirstOrDefault(p =>
            !p.IsWithdrawn &&
            ((customerId != null && p.CustomerId == customerId) ||
             (!string.IsNullOrEmpty(sessionHash) && p.CustomerSessionId == sessionHash)));

    private static bool CanAccessPlayer(OpenMatchPlayer player, string sessionHash, Guid? customerId) =>
        (customerId != null && player.CustomerId == customerId) ||
        (!string.IsNullOrEmpty(sessionHash) && player.CustomerSessionId == sessionHash);

    [HttpGet("templates")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> ListTemplates(CancellationToken ct)
    {
        var list = await db.OpenMatchTemplates
            .AsNoTracking()
            .Include(t => t.Court).ThenInclude(c => c.Venue)
            .OrderBy(t => t.Court.Name)
            .Select(t => new
            {
                t.Id,
                t.CourtId,
                venueName = t.Court.Venue != null ? t.Court.Venue.Name : "Venue",
                courtName = t.Court.Name,
                t.IsEnabled,
                t.FromHour,
                t.ToHour,
                t.MaxPlayers,
                t.PerPlayerPrice,
                t.DaysAhead,
                t.IsRecorded,
                t.IsLadiesOnly,
                t.DaysOfWeekCsv,
                t.UpdatedAtUtc
            })
            .ToListAsync(ct);
        return Ok(list);
    }

    public sealed record UpsertTemplateDto(
        bool IsEnabled,
        int FromHour,
        int ToHour,
        int MaxPlayers,
        decimal PerPlayerPrice,
        int DaysAhead = 7,
        string? DaysOfWeekCsv = null,
        bool IsRecorded = false,
        bool IsLadiesOnly = false);

    [HttpPut("templates/{courtId:guid}")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> UpsertTemplate(Guid courtId, [FromBody] UpsertTemplateDto req, CancellationToken ct)
    {
        var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == courtId, ct);
        if (court is null) return NotFound(new { message = "Court not found." });
        if (court.SportType != CourtSportType.Football)
            return BadRequest(new { message = "Open matches and recording are available for Football courts only." });

        var tpl = await db.OpenMatchTemplates.FirstOrDefaultAsync(t => t.CourtId == courtId, ct);
        if (tpl is null)
        {
            tpl = new OpenMatchTemplate
            {
                Id = Guid.NewGuid(),
                CourtId = courtId,
                VenueId = court.VenueId,
                IsEnabled = req.IsEnabled,
                FromHour = req.FromHour,
                ToHour = req.ToHour,
                MaxPlayers = req.MaxPlayers,
                PerPlayerPrice = req.PerPlayerPrice,
                DaysAhead = req.DaysAhead,
                IsRecorded = req.IsRecorded,
                IsLadiesOnly = req.IsLadiesOnly,
                DaysOfWeekCsv = req.DaysOfWeekCsv,
                UpdatedAtUtc = DateTimeOffset.UtcNow
            };
            db.OpenMatchTemplates.Add(tpl);
        }
        else
        {
            tpl.IsEnabled = req.IsEnabled;
            tpl.FromHour = req.FromHour;
            tpl.ToHour = req.ToHour;
            tpl.MaxPlayers = req.MaxPlayers;
            tpl.PerPlayerPrice = req.PerPlayerPrice;
            tpl.DaysAhead = req.DaysAhead;
            tpl.IsRecorded = req.IsRecorded;
            tpl.IsLadiesOnly = req.IsLadiesOnly;
            tpl.DaysOfWeekCsv = req.DaysOfWeekCsv;
            tpl.UpdatedAtUtc = DateTimeOffset.UtcNow;
        }

        await db.SaveChangesAsync(ct);

        if (req.IsEnabled)
        {
            await YallaMatch.Infrastructure.Services.OpenMatchDailyGenerator.RunOnceAsync(db, slotLocks, null, ct);
        }

        return Ok(tpl);
    }

    [HttpGet("owner-templates")]
    [Authorize]
    public async Task<IActionResult> ListOwnerTemplates(CancellationToken ct)
    {
        var isSuperAdmin = User.IsInRole(nameof(UserRole.SuperAdmin));
        var sub = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        Guid.TryParse(sub, out var adminId);

        var courtsQuery = db.Courts.AsNoTracking()
            .Include(c => c.Venue)
            .Where(c => c.IsActive && c.SportType == CourtSportType.Football);

        if (!isSuperAdmin)
        {
            var venueIds = await db.VenueMemberships.AsNoTracking()
                .Where(m => m.AdminId == adminId && m.IsActive)
                .Select(m => m.VenueId)
                .ToListAsync(ct);

            courtsQuery = courtsQuery.Where(c =>
                (c.VenueId.HasValue && venueIds.Contains(c.VenueId.Value)) ||
                (c.Venue != null && c.Venue.OwnerAdminId == adminId));
        }

        var courtIds = await courtsQuery.Select(c => c.Id).ToListAsync(ct);
        var templates = await db.OpenMatchTemplates.AsNoTracking()
            .Where(t => courtIds.Contains(t.CourtId))
            .Select(t => new
            {
                t.CourtId,
                t.IsEnabled,
                t.FromHour,
                t.ToHour,
                t.MaxPlayers,
                t.PerPlayerPrice,
                t.DaysAhead,
                t.IsRecorded,
                t.DaysOfWeekCsv
            })
            .ToListAsync(ct);

        return Ok(templates);
    }

    public sealed record OwnerToggleOpenPlayDto(
        bool IsEnabled,
        int? FromHour = null,
        int? ToHour = null,
        int? MaxPlayers = null,
        decimal? PerPlayerPrice = null,
        bool? IsRecorded = null,
        string? DaysOfWeekCsv = null);

    [HttpPut("owner-templates/{courtId:guid}/toggle")]
    [Authorize]
    public async Task<IActionResult> OwnerToggleOpenPlay(Guid courtId, [FromBody] OwnerToggleOpenPlayDto req, CancellationToken ct)
    {
        var court = await db.Courts.Include(c => c.Venue).FirstOrDefaultAsync(c => c.Id == courtId, ct);
        if (court is null) return NotFound(new { message = "Court not found." });
        if (court.SportType != CourtSportType.Football)
            return BadRequest(new { message = "Open Play is available for Football courts only." });

        var isSuperAdmin = User.IsInRole(nameof(UserRole.SuperAdmin));
        if (!isSuperAdmin)
        {
            var sub = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
            if (!Guid.TryParse(sub, out var adminId))
                return Forbid();

            var isOwner = court.Venue?.OwnerAdminId == adminId;
            var isMember = court.VenueId.HasValue && await db.VenueMemberships.AsNoTracking()
                .AnyAsync(m => m.VenueId == court.VenueId.Value && m.AdminId == adminId && m.IsActive, ct);
            if (!isOwner && !isMember)
                return Forbid();
        }

        var tpl = await db.OpenMatchTemplates.FirstOrDefaultAsync(t => t.CourtId == courtId, ct);
        var defaultPrice = Math.Max(10m, Math.Round(court.Price / 10m, 0));
        if (tpl is null)
        {
            var fromHour = Math.Clamp(req.FromHour ?? 20, 0, 22);
            var toHour = Math.Clamp(Math.Max(fromHour, req.ToHour ?? fromHour + 1), fromHour, 23);
            tpl = new OpenMatchTemplate
            {
                Id = Guid.NewGuid(),
                CourtId = courtId,
                VenueId = court.VenueId,
                IsEnabled = req.IsEnabled,
                FromHour = fromHour,
                ToHour = toHour,
                MaxPlayers = req.MaxPlayers ?? 10,
                PerPlayerPrice = req.PerPlayerPrice ?? defaultPrice,
                DaysAhead = 7,
                IsRecorded = req.IsRecorded ?? false,
                DaysOfWeekCsv = string.IsNullOrWhiteSpace(req.DaysOfWeekCsv) ? "0,1,2,3,4,5,6" : req.DaysOfWeekCsv.Trim(),
                UpdatedAtUtc = DateTimeOffset.UtcNow
            };
            db.OpenMatchTemplates.Add(tpl);
        }
        else
        {
            tpl.IsEnabled = req.IsEnabled;
            if (req.FromHour.HasValue)
            {
                tpl.FromHour = Math.Clamp(req.FromHour.Value, 0, 22);
            }
            if (req.ToHour.HasValue)
            {
                tpl.ToHour = Math.Clamp(Math.Max(tpl.FromHour, req.ToHour.Value), tpl.FromHour, 23);
            }
            else if (req.FromHour.HasValue && tpl.ToHour < tpl.FromHour)
            {
                tpl.ToHour = Math.Clamp(tpl.FromHour + 1, tpl.FromHour, 23);
            }
            if (req.MaxPlayers.HasValue) tpl.MaxPlayers = req.MaxPlayers.Value;
            if (req.PerPlayerPrice.HasValue) tpl.PerPlayerPrice = req.PerPlayerPrice.Value;
            if (req.IsRecorded.HasValue) tpl.IsRecorded = req.IsRecorded.Value;
            if (!string.IsNullOrWhiteSpace(req.DaysOfWeekCsv)) tpl.DaysOfWeekCsv = req.DaysOfWeekCsv.Trim();
            tpl.UpdatedAtUtc = DateTimeOffset.UtcNow;
        }

        await db.SaveChangesAsync(ct);

        int created = 0;
        if (req.IsEnabled)
        {
            var result = await YallaMatch.Infrastructure.Services.OpenMatchDailyGenerator.RunOnceAsync(db, slotLocks, null, ct);
            created = result.Created;
        }

        return Ok(new
        {
            courtId = tpl.CourtId,
            isEnabled = tpl.IsEnabled,
            fromHour = tpl.FromHour,
            toHour = tpl.ToHour,
            maxPlayers = tpl.MaxPlayers,
            perPlayerPrice = tpl.PerPlayerPrice,
            isRecorded = tpl.IsRecorded,
            daysOfWeekCsv = tpl.DaysOfWeekCsv,
            autoCreatedMatches = created
        });
    }

    [HttpPost("templates/run-now")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> RunDailyTemplatesNow(CancellationToken ct)
    {
        var (created, skippedConflict, skippedExisting, cancelled) =
            await YallaMatch.Infrastructure.Services.OpenMatchDailyGenerator.RunOnceAsync(db, slotLocks, null, ct);
        return Ok(new { created, skippedConflict, skippedExisting, cancelledUnderfilled = cancelled });
    }

    [HttpPost("{id:guid}/admin-cancel")]
    [Authorize(Roles = nameof(UserRole.SuperAdmin))]
    public async Task<IActionResult> AdminCancelOpenMatch(Guid id, [FromQuery] string? reason = null, CancellationToken ct = default)
    {
        var match = await db.OpenMatches.Include(m => m.Players).FirstOrDefaultAsync(m => m.Id == id, ct);
        if (match is null) return NotFound();

        match.Status = OpenMatchStatus.Cancelled;
        match.CancellationReason = string.IsNullOrWhiteSpace(reason) ? "Cancelled by SuperAdmin" : reason.Trim();
        foreach (var p in match.Players.Where(x => !x.IsWithdrawn && x.PaymentStatus == PaymentStatus.Approved))
        {
            p.PaymentStatus = PaymentStatus.Refunded;
        }

        var nowUtc = DateTimeOffset.UtcNow;
        foreach (var p in match.Players.Where(x => !x.IsWithdrawn))
        {
            if (p.CustomerId.HasValue || !string.IsNullOrWhiteSpace(p.CustomerSessionId))
            {
                db.AppNotifications.Add(new AppNotification
                {
                    RecipientUserId = p.CustomerId,
                    RecipientSessionId = string.IsNullOrWhiteSpace(p.CustomerSessionId) ? null : p.CustomerSessionId,
                    Type = "OPEN_MATCH_CANCELLED",
                    Title = "Open Match Cancelled",
                    Body = $"{match.Title} on {match.Date} was cancelled. {match.CancellationReason}",
                    ReferenceId = match.Id.ToString(),
                    CreatedAtUtc = nowUtc
                });
            }
        }

        await slotLocks.ReleaseSlotsAsync(match.Id, match.CourtId, match.Date, match.FromHour, match.ToHour, match.CancellationReason, ct);
        await db.SaveChangesAsync(ct);
        return Ok(new { matchId = match.Id, status = match.Status.ToString() });
    }
}
