using System.Data;
using System.Globalization;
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
            .Where(m => m.Status != OpenMatchStatus.Cancelled)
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
                        p.JoinedAtUtc
                    })
                    .ToList()
            })
            .ToListAsync();

        var dtos = rows.Select(m =>
        {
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
                p.JoinedAtUtc)).ToList();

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
                playerDtos);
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
            : null;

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
            : null;

        var playerName = !string.IsNullOrWhiteSpace(request.PlayerName)
            ? request.PlayerName.Trim()
            : customer?.Name;
        var playerPhone = !string.IsNullOrWhiteSpace(request.PlayerPhone)
            ? request.PlayerPhone.Trim()
            : customer?.Phone;

        if (string.IsNullOrWhiteSpace(playerName) || string.IsNullOrWhiteSpace(playerPhone))
            return BadRequest("Your name and phone number are required to join.");

        var nowUtc = DateTimeOffset.UtcNow;
        var player = new OpenMatchPlayer
        {
            OpenMatchId = match.Id,
            CustomerId = customer?.Id,
            CustomerSessionId = sessionHash,
            PlayerName = playerName,
            PlayerPhone = playerPhone,
            AmountDue = match.PerPlayerPrice,
            PaymentStatus = PaymentStatus.NotUploaded,
            TrackingCode = Codes.NewTrackingCode(),
            JoinedAtUtc = nowUtc
        };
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
}
