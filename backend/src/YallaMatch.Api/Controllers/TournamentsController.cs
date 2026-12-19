using System.Data;
using System.Globalization;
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
[Route("api/tournaments")]
public sealed class TournamentsController(
    YallaMatchDbContext db,
    ICourtSlotLockService slotLocks) : ControllerBase
{
    private static readonly TimeSpan CairoOffset = TimeSpan.FromHours(2);

    [HttpGet]
    [EnableRateLimiting("customer-read")]
    public async Task<IActionResult> GetTournaments([FromQuery] string? sportType = null)
    {
        CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId);
        await EnforceDeadlinesAsync();

        var query = db.FriendlyTournaments
            .AsNoTracking()
            .Where(t =>
                t.Status != FriendlyTournamentStatus.Cancelled &&
                t.Status != FriendlyTournamentStatus.Completed &&
                (t.Status != FriendlyTournamentStatus.PendingActivation ||
                 (customerId != null && t.OrganizerCustomerId == customerId) ||
                 (!string.IsNullOrEmpty(sessionHash) && t.OrganizerSessionId == sessionHash)))
            .AsQueryable();

        if (!string.IsNullOrWhiteSpace(sportType) &&
            !sportType.Equals("All", StringComparison.OrdinalIgnoreCase) &&
            Enum.TryParse<CourtSportType>(sportType, ignoreCase: true, out var parsedSport))
        {
            query = query.Where(t => t.SportType == parsedSport);
        }

        // Project directly in SQL so large base64 ScreenshotPath blobs are never loaded on list queries.
        var rows = await query
            .OrderByDescending(t => t.CreatedAtUtc)
            .Select(t => new
            {
                t.Id,
                t.CourtId,
                CourtName = t.Court.Name,
                CourtPlace = t.Court.Place,
                CourtPaymentPhone = t.Court.PaymentPhone,
                t.Title,
                SportType = t.SportType.ToString(),
                t.Format,
                t.Level,
                t.MatchDays,
                t.SchedulingMode,
                t.DurationDays,
                t.Date,
                t.EndDate,
                t.FromHour,
                t.ToHour,
                t.CourtBookingPrice,
                t.TeamShareAmount,
                t.ActivationFeeAmount,
                ActivationPaymentStatus = t.ActivationPaymentStatus.ToString(),
                ActivationScreenshotUploaded = t.ActivationScreenshotPath != null && t.ActivationScreenshotPath != "",
                t.ActivationRejectionReason,
                t.MaxTeams,
                Status = t.Status.ToString(),
                t.RegistrationDeadlineUtc,
                t.PaymentDeadlineUtc,
                t.CancellationReason,
                t.CreatedAtUtc,
                t.OrganizerCustomerId,
                t.OrganizerSessionId,
                HasSchedule = t.Matches.Any(m => m.IsScheduled),
                Teams = t.Teams
                    .Where(tm => tm.Status != TournamentTeamStatus.Withdrawn && tm.Status != TournamentTeamStatus.Rejected)
                    .OrderBy(tm => tm.JoinedAtUtc)
                    .Select(tm => new
                    {
                        tm.Id,
                        tm.TournamentId,
                        tm.CustomerId,
                        tm.CustomerSessionId,
                        tm.TeamName,
                        tm.CaptainName,
                        tm.CaptainPhone,
                        tm.AmountDue,
                        Status = tm.Status.ToString(),
                        PaymentStatus = tm.PaymentStatus.ToString(),
                        HasScreenshot = tm.ScreenshotPath != null && tm.ScreenshotPath != "",
                        tm.QrToken,
                        tm.TrackingCode,
                        tm.RejectionReason,
                        tm.JoinedAtUtc
                    })
                    .ToList(),
                Matches = t.Matches
                    .OrderBy(m => m.RoundNumber)
                    .ThenBy(m => m.Date)
                    .ThenBy(m => m.FromHour)
                    .Select(m => new TournamentMatchDto(
                        m.Id,
                        m.TournamentId,
                        m.RoundNumber,
                        m.MatchLabel,
                        m.HomeTeamName,
                        m.AwayTeamName,
                        m.Date,
                        m.FromHour,
                        m.ToHour,
                        m.IsScheduled))
                    .ToList()
            })
            .ToListAsync();

        var dtos = rows.Select(t =>
        {
            var isOrg = (customerId != null && t.OrganizerCustomerId == customerId) ||
                        (!string.IsNullOrEmpty(sessionHash) && t.OrganizerSessionId == sessionHash);

            var teamDtos = t.Teams.Select(tm => new TournamentTeamDto(
                tm.Id,
                tm.TournamentId,
                tm.TeamName,
                tm.CaptainName,
                tm.CaptainPhone,
                tm.AmountDue,
                tm.Status,
                tm.PaymentStatus,
                tm.HasScreenshot,
                null,
                tm.QrToken,
                tm.TrackingCode,
                tm.RejectionReason,
                t.HasSchedule,
                tm.JoinedAtUtc)).ToList();

            var myTeamRow = t.Teams.FirstOrDefault(tm =>
                (customerId != null && tm.CustomerId == customerId) ||
                (!string.IsNullOrEmpty(sessionHash) && tm.CustomerSessionId == sessionHash));

            var myTeamDto = myTeamRow is null
                ? null
                : teamDtos.FirstOrDefault(d => d.Id == myTeamRow.Id);

            return new FriendlyTournamentDto(
                t.Id,
                t.CourtId,
                t.CourtName,
                t.CourtPlace,
                t.CourtPaymentPhone,
                t.Title,
                t.SportType,
                t.Format,
                t.Level,
                t.MatchDays,
                t.SchedulingMode,
                t.DurationDays,
                t.Date,
                string.IsNullOrWhiteSpace(t.EndDate) ? t.Date : t.EndDate,
                t.FromHour,
                t.ToHour,
                t.CourtBookingPrice,
                t.TeamShareAmount,
                t.ActivationFeeAmount,
                t.ActivationPaymentStatus,
                t.ActivationScreenshotUploaded,
                null,
                t.ActivationRejectionReason,
                teamDtos.Count,
                t.MaxTeams,
                t.Status,
                t.RegistrationDeadlineUtc,
                t.PaymentDeadlineUtc,
                t.CancellationReason,
                t.CreatedAtUtc,
                isOrg,
                myTeamDto,
                teamDtos,
                t.Matches);
        }).ToList();

        return Ok(dtos);
    }

    [HttpGet("{id:guid}")]
    [EnableRateLimiting("customer-read")]
    public async Task<IActionResult> GetTournamentById(Guid id)
    {
        CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId);
        await EnforceDeadlinesAsync();

        var tournament = await db.FriendlyTournaments
            .AsNoTracking()
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);

        if (tournament is null) return NotFound("Tournament not found.");

        var myTeam = ResolveMyTeam(tournament, sessionHash, customerId);
        return Ok(tournament.ToDto(myTeam, IsOrganizer(tournament, sessionHash, customerId)));
    }

    [HttpPost]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> CreateTournament(CreateFriendlyTournamentRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        if (customerId is null)
            return StatusCode(StatusCodes.Status403Forbidden, "You must have a player account to create a tournament.");

        var title = request.Title.Trim();
        if (title.Length < 3) return BadRequest("Tournament title must be at least 3 characters.");
        if (request.MaxTeams < 2 || request.MaxTeams > 32)
            return BadRequest("Max teams must be between 2 and 32.");
        if (!DateOnly.TryParseExact(request.Date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var parsedDate))
            return BadRequest("Use yyyy-MM-dd date format.");
        if (request.FromHour < 0 || request.FromHour > 23 || request.ToHour < request.FromHour || request.ToHour > 23)
            return BadRequest("Hours must be between 0 and 23.");

        var durationDays = Math.Clamp(request.DurationDays <= 0 ? 1 : request.DurationDays, 1, 90);
        var endDate = parsedDate.AddDays(durationDays - 1).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        var schedulingMode = request.SchedulingMode?.Trim().Equals("PerMatch", StringComparison.OrdinalIgnoreCase) == true
            ? "PerMatch"
            : "AllAtOnce";

        var startUtc = new DateTimeOffset(parsedDate.ToDateTime(new TimeOnly(request.FromHour, 0)), CairoOffset).ToUniversalTime();
        var nowUtc = DateTimeOffset.UtcNow;
        if (startUtc <= nowUtc.AddHours(48))
            return BadRequest("Tournament start time must be at least 48 hours from now so teams can register and pay before deadlines.");

        var registrationDeadlineUtc = startUtc.AddHours(-48);
        var paymentDeadlineUtc = startUtc.AddHours(-24);

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);
        try
        {
            var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == request.CourtId && c.IsActive);
            if (court is null) return NotFound("Court not found.");

            var hours = request.ToHour - request.FromHour + 1;
            var totalBookingPrice = court.Price * hours;
            var teamShare = Math.Round(totalBookingPrice / 2m, 2);

            var tournament = new FriendlyTournament
            {
                VenueId = court.VenueId,
                CourtId = court.Id,
                OrganizerCustomerId = customerId,
                OrganizerSessionId = sessionHash,
                Title = title,
                SportType = court.SportType,
                Format = string.IsNullOrWhiteSpace(request.Format) ? "League (Round Robin)" : request.Format.Trim(),
                Level = string.IsNullOrWhiteSpace(request.Level) ? "All levels" : request.Level.Trim(),
                MatchDays = string.IsNullOrWhiteSpace(request.MatchDays) ? "Single Day" : request.MatchDays.Trim(),
                SchedulingMode = schedulingMode,
                DurationDays = durationDays,
                Date = request.Date,
                EndDate = endDate,
                FromHour = request.FromHour,
                ToHour = request.ToHour,
                CourtBookingPrice = totalBookingPrice,
                TeamShareAmount = teamShare,
                ActivationFeeAmount = 100m,
                ActivationPaymentStatus = PaymentStatus.NotUploaded,
                MaxTeams = request.MaxTeams,
                Status = FriendlyTournamentStatus.PendingActivation,
                RegistrationDeadlineUtc = registrationDeadlineUtc,
                PaymentDeadlineUtc = paymentDeadlineUtc,
                CreatedAtUtc = nowUtc
            };

            await slotLocks.AcquireSlotsAsync(
                court.Id,
                request.Date,
                request.FromHour,
                request.ToHour,
                allocationType: "FriendlyTournament",
                ownerId: tournament.Id,
                holdExpiresAtUtc: null,
                broadcastStatus: "Held",
                reason: $"Friendly: {title}");

            TournamentTeam? organizerTeam = null;
            if (!string.IsNullOrWhiteSpace(request.TeamName))
            {
                var customer = await db.Customers.FirstOrDefaultAsync(c => c.Id == customerId.Value);

                organizerTeam = new TournamentTeam
                {
                    TournamentId = tournament.Id,
                    CustomerId = customer?.Id,
                    CustomerSessionId = sessionHash,
                    TeamName = request.TeamName.Trim(),
                    CaptainName = !string.IsNullOrWhiteSpace(request.CaptainName)
                        ? request.CaptainName.Trim()
                        : customer?.Name,
                    CaptainPhone = !string.IsNullOrWhiteSpace(request.CaptainPhone)
                        ? request.CaptainPhone.Trim()
                        : customer?.Phone,
                    AmountDue = teamShare,
                    Status = TournamentTeamStatus.AwaitingPaymentScreenshot,
                    PaymentStatus = PaymentStatus.NotUploaded,
                    TrackingCode = Codes.NewTrackingCode(),
                    JoinedAtUtc = nowUtc
                };
                organizerTeam.QrToken = Codes.NewQrToken(organizerTeam.Id);
                tournament.Teams.Add(organizerTeam);
                UpdateTournamentStatus(tournament);
            }

            if (request.Matches is not null && request.Matches.Count > 0)
            {
                foreach (var m in request.Matches)
                {
                    tournament.Matches.Add(new TournamentMatch
                    {
                        TournamentId = tournament.Id,
                        RoundNumber = Math.Max(1, m.RoundNumber),
                        MatchLabel = string.IsNullOrWhiteSpace(m.MatchLabel) ? "Match" : m.MatchLabel.Trim(),
                        HomeTeamName = string.IsNullOrWhiteSpace(m.HomeTeamName) ? "TBD" : m.HomeTeamName.Trim(),
                        AwayTeamName = string.IsNullOrWhiteSpace(m.AwayTeamName) ? "TBD" : m.AwayTeamName.Trim(),
                        Date = string.IsNullOrWhiteSpace(m.Date) ? request.Date : m.Date.Trim(),
                        FromHour = Math.Clamp(m.FromHour, 0, 23),
                        ToHour = Math.Clamp(m.ToHour < m.FromHour ? m.FromHour : m.ToHour, 0, 23),
                        IsScheduled = m.IsScheduled,
                        CreatedAtUtc = nowUtc
                    });
                }
            }

            db.FriendlyTournaments.Add(tournament);
            await db.SaveChangesAsync();
            await transaction.CommitAsync();

            tournament.Court = court;
            return Created($"/api/tournaments/{tournament.Id}", tournament.ToDto(organizerTeam, isOrganizer: true));
        }
        catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
        {
            await transaction.RollbackAsync();
            return Conflict("Selected court time is unavailable.");
        }
    }

    [HttpPost("{id:guid}/matches")]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> UpsertMatch(Guid id, UpsertTournamentMatchRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var tournament = await db.FriendlyTournaments
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);
        if (tournament is null) return NotFound("Tournament not found.");
        if (!IsOrganizer(tournament, sessionHash, customerId))
            return StatusCode(StatusCodes.Status403Forbidden, "Only the tournament organizer can schedule matches.");

        var date = string.IsNullOrWhiteSpace(request.Date) ? tournament.Date : request.Date.Trim();
        var fromHr = Math.Clamp(request.FromHour, 0, 23);
        var toHr = Math.Clamp(request.ToHour < fromHr ? fromHr : request.ToHour, 0, 23);

        TournamentMatch? match = request.MatchId is Guid mId
            ? tournament.Matches.FirstOrDefault(m => m.Id == mId)
            : null;

        if (match is null)
        {
            match = new TournamentMatch
            {
                TournamentId = tournament.Id,
                RoundNumber = Math.Max(1, request.RoundNumber),
                MatchLabel = string.IsNullOrWhiteSpace(request.MatchLabel)
                    ? $"Match {tournament.Matches.Count + 1}"
                    : request.MatchLabel.Trim(),
                HomeTeamName = string.IsNullOrWhiteSpace(request.HomeTeamName) ? "TBD" : request.HomeTeamName.Trim(),
                AwayTeamName = string.IsNullOrWhiteSpace(request.AwayTeamName) ? "TBD" : request.AwayTeamName.Trim(),
                Date = date,
                FromHour = fromHr,
                ToHour = toHr,
                IsScheduled = request.IsScheduled
            };
            db.TournamentMatches.Add(match);
            tournament.Matches.Add(match);
        }
        else
        {
            match.RoundNumber = Math.Max(1, request.RoundNumber);
            if (!string.IsNullOrWhiteSpace(request.MatchLabel)) match.MatchLabel = request.MatchLabel.Trim();
            if (!string.IsNullOrWhiteSpace(request.HomeTeamName)) match.HomeTeamName = request.HomeTeamName.Trim();
            if (!string.IsNullOrWhiteSpace(request.AwayTeamName)) match.AwayTeamName = request.AwayTeamName.Trim();
            match.Date = date;
            match.FromHour = fromHr;
            match.ToHour = toHr;
            match.IsScheduled = request.IsScheduled;
        }

        await db.SaveChangesAsync();
        var myTeam = ResolveMyTeam(tournament, sessionHash, customerId);
        return Ok(tournament.ToDto(myTeam, isOrganizer: true));
    }

    [HttpPost("{id:guid}/matches/generate")]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> GenerateFixtures(Guid id)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var tournament = await db.FriendlyTournaments
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);
        if (tournament is null) return NotFound("Tournament not found.");
        if (!IsOrganizer(tournament, sessionHash, customerId))
            return StatusCode(StatusCodes.Status403Forbidden, "Only the tournament organizer can generate fixtures.");

        var activeTeams = tournament.Teams
            .Where(t => t.Status != TournamentTeamStatus.Withdrawn && t.Status != TournamentTeamStatus.Rejected)
            .OrderBy(t => t.JoinedAtUtc)
            .Select(t => t.TeamName)
            .ToList();

        var teamCount = Math.Max(2, activeTeams.Count > 1 ? activeTeams.Count : tournament.MaxTeams);
        while (activeTeams.Count < teamCount)
        {
            activeTeams.Add($"Team {activeTeams.Count + 1}");
        }

        if (tournament.Matches.Count > 0)
        {
            db.TournamentMatches.RemoveRange(tournament.Matches);
            tournament.Matches.Clear();
        }

        var isLeague = tournament.Format.Contains("League", StringComparison.OrdinalIgnoreCase) ||
                       tournament.Format.Contains("Round", StringComparison.OrdinalIgnoreCase);
        var autoSchedule = !tournament.SchedulingMode.Equals("PerMatch", StringComparison.OrdinalIgnoreCase);
        DateOnly.TryParseExact(tournament.Date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var baseDate);
        if (baseDate == default) baseDate = DateOnly.FromDateTime(DateTime.UtcNow.AddDays(3));

        var matchIndex = 0;
        if (isLeague)
        {
            // Round-robin: everyone plays everyone
            var list = new List<string>(activeTeams);
            if (list.Count % 2 != 0) list.Add("BYE");
            var rounds = list.Count - 1;
            var half = list.Count / 2;

            for (var r = 0; r < rounds; r++)
            {
                var dayOffset = r % Math.Max(1, tournament.DurationDays);
                var matchDate = baseDate.AddDays(dayOffset).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

                for (var i = 0; i < half; i++)
                {
                    var home = list[i];
                    var away = list[list.Count - 1 - i];
                    if (home == "BYE" || away == "BYE") continue;

                    var hour = Math.Clamp(tournament.FromHour + (matchIndex % 3), 0, 23);
                    matchIndex++;

                    var m = new TournamentMatch
                    {
                        TournamentId = tournament.Id,
                        RoundNumber = r + 1,
                        MatchLabel = $"Round {r + 1} · Match {matchIndex}",
                        HomeTeamName = home,
                        AwayTeamName = away,
                        Date = matchDate,
                        FromHour = hour,
                        ToHour = hour,
                        IsScheduled = autoSchedule
                    };
                    db.TournamentMatches.Add(m);
                    tournament.Matches.Add(m);
                }

                var last = list[^1];
                list.RemoveAt(list.Count - 1);
                list.Insert(1, last);
            }
        }
        else
        {
            // Knockout Round 1 pairings
            for (var i = 0; i < activeTeams.Count - 1; i += 2)
            {
                var dayOffset = matchIndex % Math.Max(1, tournament.DurationDays);
                var matchDate = baseDate.AddDays(dayOffset).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
                var hour = Math.Clamp(tournament.FromHour + (matchIndex % 3), 0, 23);
                matchIndex++;

                var m = new TournamentMatch
                {
                    TournamentId = tournament.Id,
                    RoundNumber = 1,
                    MatchLabel = activeTeams.Count == 2 ? "Final" : $"Knockout · Match {matchIndex}",
                    HomeTeamName = activeTeams[i],
                    AwayTeamName = activeTeams[i + 1],
                    Date = matchDate,
                    FromHour = hour,
                    ToHour = hour,
                    IsScheduled = autoSchedule
                };
                db.TournamentMatches.Add(m);
                tournament.Matches.Add(m);
            }
        }

        await db.SaveChangesAsync();
        var myTeam = ResolveMyTeam(tournament, sessionHash, customerId);
        return Ok(tournament.ToDto(myTeam, isOrganizer: true));
    }

    [HttpPost("{id:guid}/join")]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> JoinTournament(Guid id, JoinFriendlyTournamentRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var teamName = request.TeamName.Trim();
        if (teamName.Length < 2) return BadRequest("Team name must be at least 2 characters.");
        if (customerId is null && string.IsNullOrWhiteSpace(request.CaptainPhone))
            return BadRequest("Captain phone number is required when joining without an account.");

        await EnforceDeadlinesAsync();

        var tournament = await db.FriendlyTournaments
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);

        if (tournament is null) return NotFound("Tournament not found.");
        if (tournament.Status == FriendlyTournamentStatus.PendingActivation)
            return Conflict("Tournament is awaiting activation fee approval before teams can join.");
        if (tournament.Status is FriendlyTournamentStatus.Cancelled or FriendlyTournamentStatus.Completed or FriendlyTournamentStatus.Ongoing)
            return Conflict("This competition is no longer accepting teams.");
        if (DateTimeOffset.UtcNow >= tournament.RegistrationDeadlineUtc)
            return Conflict("Registration deadline (48h before start) has passed.");

        var existingTeam = ResolveMyTeam(tournament, sessionHash, customerId);
        if (existingTeam is not null)
            return Ok(tournament.ToDto(existingTeam, IsOrganizer(tournament, sessionHash, customerId)));

        var activeCount = tournament.Teams.Count(t =>
            t.Status != TournamentTeamStatus.Withdrawn && t.Status != TournamentTeamStatus.Rejected);
        if (activeCount >= tournament.MaxTeams)
            return Conflict("This competition is already full.");

        Customer? customer = customerId is Guid cId
            ? await db.Customers.FirstOrDefaultAsync(c => c.Id == cId)
            : null;

        var team = new TournamentTeam
        {
            TournamentId = tournament.Id,
            CustomerId = customer?.Id,
            CustomerSessionId = sessionHash,
            TeamName = teamName,
            CaptainName = !string.IsNullOrWhiteSpace(request.CaptainName) ? request.CaptainName.Trim() : customer?.Name,
            CaptainPhone = !string.IsNullOrWhiteSpace(request.CaptainPhone) ? request.CaptainPhone.Trim() : customer?.Phone,
            AmountDue = tournament.TeamShareAmount,
            Status = TournamentTeamStatus.AwaitingPaymentScreenshot,
            PaymentStatus = PaymentStatus.NotUploaded,
            TrackingCode = Codes.NewTrackingCode(),
            JoinedAtUtc = DateTimeOffset.UtcNow
        };
        team.QrToken = Codes.NewQrToken(team.Id);

        db.TournamentTeams.Add(team);
        tournament.Teams.Add(team);

        // Replace the first placeholder ("Team N") in existing fixtures with the newly joined team name.
        var placeholder = tournament.Matches
            .SelectMany(m => new[] { m.HomeTeamName, m.AwayTeamName })
            .FirstOrDefault(n => n.StartsWith("Team ", StringComparison.OrdinalIgnoreCase));
        if (!string.IsNullOrWhiteSpace(placeholder))
        {
            foreach (var match in tournament.Matches)
            {
                if (string.Equals(match.HomeTeamName, placeholder, StringComparison.OrdinalIgnoreCase))
                    match.HomeTeamName = team.TeamName;
                if (string.Equals(match.AwayTeamName, placeholder, StringComparison.OrdinalIgnoreCase))
                    match.AwayTeamName = team.TeamName;
            }
        }

        UpdateTournamentStatus(tournament);

        await db.SaveChangesAsync();
        return Ok(tournament.ToDto(team, IsOrganizer(tournament, sessionHash, customerId)));
    }

    [HttpPost("{id:guid}/teams/{teamId:guid}/payment-screenshot")]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(ImageUploads.MaxImageSizeBytes)]
    [EnableRateLimiting("uploads")]
    public async Task<IActionResult> UploadTeamPaymentScreenshot(
        Guid id,
        Guid teamId,
        [FromForm(Name = "screenshot")] IFormFile? screenshot)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();
        if (!ImageUploads.TryValidate(screenshot, out var contentType, out _, out var validationError))
            return BadRequest(validationError);

        await EnforceDeadlinesAsync();

        var team = await db.TournamentTeams
            .Include(t => t.Tournament)
                .ThenInclude(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == teamId && t.TournamentId == id);
        if (team is null) return NotFound("Team registration not found.");
        if (!CanAccessTeam(team, sessionHash, customerId)) return Forbid();
        if (team.Status == TournamentTeamStatus.Withdrawn || team.Tournament.Status == FriendlyTournamentStatus.Cancelled)
            return Conflict("This competition or registration is no longer active.");
        if (team.Tournament.PaymentDeadlineUtc > DateTimeOffset.MinValue &&
            DateTimeOffset.UtcNow >= team.Tournament.PaymentDeadlineUtc)
            return Conflict("Payment deadline (24h before start) has passed.");

        var hasScheduledMatch = team.Tournament.Matches.Any(m => m.IsScheduled);
        if (!hasScheduledMatch)
            return Conflict("Payment is enabled only after the tournament match schedule is set.");

        byte[] imageBytes;
        await using (var memoryStream = new MemoryStream())
        {
            await screenshot!.CopyToAsync(memoryStream);
            imageBytes = memoryStream.ToArray();
        }

        team.ScreenshotPath = $"data:{contentType};base64,{Convert.ToBase64String(imageBytes)}";
        team.PaymentStatus = PaymentStatus.PendingVerification;
        team.Status = TournamentTeamStatus.PendingPaymentVerification;
        team.RejectionReason = null;
        team.UploadedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync();
        return Ok(team.ToDto(matchScheduled: true));
    }

    [HttpPost("{id:guid}/activation-screenshot")]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(ImageUploads.MaxImageSizeBytes)]
    [EnableRateLimiting("uploads")]
    public async Task<IActionResult> UploadActivationScreenshot(
        Guid id,
        [FromForm(Name = "screenshot")] IFormFile? screenshot)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();
        if (!ImageUploads.TryValidate(screenshot, out var contentType, out _, out var validationError))
            return BadRequest(validationError);

        var tournament = await db.FriendlyTournaments
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);
        if (tournament is null) return NotFound("Tournament not found.");
        if (!IsOrganizer(tournament, sessionHash, customerId))
            return StatusCode(StatusCodes.Status403Forbidden, "Only the organizer can upload the activation receipt.");
        if (tournament.Status == FriendlyTournamentStatus.Cancelled)
            return Conflict("This tournament is cancelled.");

        byte[] imageBytes;
        await using (var memoryStream = new MemoryStream())
        {
            await screenshot!.CopyToAsync(memoryStream);
            imageBytes = memoryStream.ToArray();
        }

        tournament.ActivationScreenshotPath = $"data:{contentType};base64,{Convert.ToBase64String(imageBytes)}";
        tournament.ActivationPaymentStatus = PaymentStatus.PendingVerification;
        tournament.ActivationRejectionReason = null;
        tournament.ActivationUploadedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync();
        var myTeam = ResolveMyTeam(tournament, sessionHash, customerId);
        return Ok(tournament.ToDto(myTeam, isOrganizer: true));
    }

    [HttpDelete("{id:guid}/teams/{teamId:guid}")]
    public async Task<IActionResult> WithdrawTeam(Guid id, Guid teamId)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var tournament = await db.FriendlyTournaments
            .Include(t => t.Teams)
            .FirstOrDefaultAsync(t => t.Id == id);
        if (tournament is null) return NotFound();

        var team = tournament.Teams.FirstOrDefault(t => t.Id == teamId);
        if (team is null) return NotFound();
        if (!CanAccessTeam(team, sessionHash, customerId)) return Forbid();
        if (team.Status == TournamentTeamStatus.Approved)
            return Conflict("Approved teams cannot withdraw directly; please contact the venue.");

        team.Status = TournamentTeamStatus.Withdrawn;
        UpdateTournamentStatus(tournament);
        await db.SaveChangesAsync();
        return NoContent();
    }

    private async Task EnforceDeadlinesAsync()
    {
        var nowUtc = DateTimeOffset.UtcNow;
        var hasDue = await db.FriendlyTournaments.AnyAsync(t =>
            (t.Status == FriendlyTournamentStatus.Open ||
             t.Status == FriendlyTournamentStatus.AlmostFull ||
             t.Status == FriendlyTournamentStatus.Full) &&
            ((t.RegistrationDeadlineUtc > DateTimeOffset.MinValue && t.RegistrationDeadlineUtc <= nowUtc) ||
             (t.PaymentDeadlineUtc > DateTimeOffset.MinValue && t.PaymentDeadlineUtc <= nowUtc)));
        if (!hasDue) return;

        var candidates = await db.FriendlyTournaments
            .Include(t => t.Teams)
            .Where(t =>
                (t.Status == FriendlyTournamentStatus.Open ||
                 t.Status == FriendlyTournamentStatus.AlmostFull ||
                 t.Status == FriendlyTournamentStatus.Full) &&
                ((t.RegistrationDeadlineUtc > DateTimeOffset.MinValue && t.RegistrationDeadlineUtc <= nowUtc) ||
                 (t.PaymentDeadlineUtc > DateTimeOffset.MinValue && t.PaymentDeadlineUtc <= nowUtc)))
            .ToListAsync();

        if (candidates.Count == 0) return;

        var changed = false;
        foreach (var tournament in candidates)
        {
            var activeTeams = tournament.Teams
                .Where(t => t.Status != TournamentTeamStatus.Withdrawn && t.Status != TournamentTeamStatus.Rejected)
                .ToList();

            if (tournament.RegistrationDeadlineUtc > DateTimeOffset.MinValue &&
                nowUtc >= tournament.RegistrationDeadlineUtc &&
                activeTeams.Count < tournament.MaxTeams)
            {
                tournament.Status = FriendlyTournamentStatus.Cancelled;
                tournament.CancellationReason = "Cancelled: minimum teams not reached 48h before start.";
                await slotLocks.ReleaseSlotsAsync(
                    tournament.Id,
                    tournament.CourtId,
                    tournament.Date,
                    tournament.FromHour,
                    tournament.ToHour,
                    tournament.CancellationReason);
                changed = true;
                continue;
            }

            if (tournament.PaymentDeadlineUtc > DateTimeOffset.MinValue &&
                nowUtc >= tournament.PaymentDeadlineUtc)
            {
                foreach (var team in activeTeams)
                {
                    if (team.PaymentStatus is PaymentStatus.NotUploaded or PaymentStatus.Rejected)
                    {
                        team.Status = TournamentTeamStatus.Withdrawn;
                        changed = true;
                    }
                }

                var paidCount = tournament.Teams.Count(t =>
                    t.Status != TournamentTeamStatus.Withdrawn &&
                    t.Status != TournamentTeamStatus.Rejected &&
                    (t.PaymentStatus == PaymentStatus.PendingVerification || t.PaymentStatus == PaymentStatus.Approved));

                if (paidCount < tournament.MaxTeams)
                {
                    tournament.Status = FriendlyTournamentStatus.Cancelled;
                    tournament.CancellationReason = "Cancelled: team payments not completed 24h before start.";
                    await slotLocks.ReleaseSlotsAsync(
                        tournament.Id,
                        tournament.CourtId,
                        tournament.Date,
                        tournament.FromHour,
                        tournament.ToHour,
                        tournament.CancellationReason);
                    changed = true;
                }
            }
        }

        if (changed)
        {
            await db.SaveChangesAsync();
        }
    }

    private static bool IsOrganizer(FriendlyTournament tournament, string sessionHash, Guid? customerId) =>
        (customerId != null && tournament.OrganizerCustomerId == customerId) ||
        (!string.IsNullOrEmpty(sessionHash) && tournament.OrganizerSessionId == sessionHash);

    private static TournamentTeam? ResolveMyTeam(
        FriendlyTournament tournament,
        string sessionHash,
        Guid? customerId) =>
        tournament.Teams.FirstOrDefault(t =>
            t.Status != TournamentTeamStatus.Withdrawn &&
            ((customerId != null && t.CustomerId == customerId) ||
             (!string.IsNullOrEmpty(sessionHash) && t.CustomerSessionId == sessionHash)));

    private static bool CanAccessTeam(TournamentTeam team, string sessionHash, Guid? customerId) =>
        (customerId != null && team.CustomerId == customerId) ||
        (!string.IsNullOrEmpty(sessionHash) && team.CustomerSessionId == sessionHash);

    private static void UpdateTournamentStatus(FriendlyTournament tournament)
    {
        if (tournament.Status is FriendlyTournamentStatus.PendingActivation or FriendlyTournamentStatus.Cancelled or FriendlyTournamentStatus.Completed or FriendlyTournamentStatus.Ongoing)
            return;

        var activeCount = tournament.Teams.Count(t =>
            t.Status != TournamentTeamStatus.Withdrawn && t.Status != TournamentTeamStatus.Rejected);

        if (activeCount >= tournament.MaxTeams)
            tournament.Status = FriendlyTournamentStatus.Full;
        else if (activeCount >= Math.Max(1, tournament.MaxTeams - 2))
            tournament.Status = FriendlyTournamentStatus.AlmostFull;
        else
            tournament.Status = FriendlyTournamentStatus.Open;
    }

    public sealed record CreateCompanyTournamentDto(
        Guid CourtId,
        string Title,
        string Format,
        string Date,
        int FromHour,
        int ToHour,
        int MaxTeams,
        decimal TeamShareAmount);

    [HttpPost("company")]
    [Authorize(Roles = $"{nameof(UserRole.SuperAdmin)},{nameof(UserRole.Staff)}")]
    public async Task<IActionResult> CreateCompanyTournament([FromBody] CreateCompanyTournamentDto req, CancellationToken ct)
    {
        var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == req.CourtId, ct);
        if (court is null) return NotFound(new { message = "Court not found." });

        var tournament = new FriendlyTournament
        {
            Id = Guid.NewGuid(),
            VenueId = court.VenueId,
            CourtId = court.Id,
            OrganizerSessionId = "yalla-match-company",
            Title = req.Title.Trim(),
            SportType = court.SportType,
            Format = string.IsNullOrWhiteSpace(req.Format) ? "League (Round Robin)" : req.Format.Trim(),
            Date = req.Date,
            EndDate = req.Date,
            FromHour = req.FromHour,
            ToHour = req.ToHour,
            CourtBookingPrice = court.Price * Math.Max(1, req.ToHour - req.FromHour),
            TeamShareAmount = req.TeamShareAmount,
            ActivationFeeAmount = 0m,
            ActivationPaymentStatus = PaymentStatus.Approved,
            MaxTeams = req.MaxTeams,
            Status = FriendlyTournamentStatus.Open,
            IsYallaMatchHosted = true,
            RegistrationDeadlineUtc = DateTimeOffset.UtcNow.AddDays(7),
            PaymentDeadlineUtc = DateTimeOffset.UtcNow.AddDays(7)
        };

        db.FriendlyTournaments.Add(tournament);
        await db.SaveChangesAsync(ct);

        return Created($"/api/tournaments/{tournament.Id}", new
        {
            tournament.Id,
            tournament.Title,
            tournament.Format,
            status = tournament.Status.ToString(),
            tournament.IsYallaMatchHosted,
            tournament.MaxTeams
        });
    }

    [HttpGet("{id:guid}/standings")]
    public async Task<IActionResult> GetStandings(Guid id, CancellationToken ct)
    {
        var tournament = await db.FriendlyTournaments
            .AsNoTracking()
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id, ct);

        if (tournament is null) return NotFound();

        var table = tournament.Teams
            .Where(t => t.Status != TournamentTeamStatus.Withdrawn && t.Status != TournamentTeamStatus.Rejected)
            .ToDictionary(t => t.TeamName, t => new int[7]); // [P, W, D, L, GF, GA, Pts]

        foreach (var m in tournament.Matches.Where(m => m.IsCompleted && m.HomeScore != null && m.AwayScore != null))
        {
            if (!table.TryGetValue(m.HomeTeamName, out var home) || !table.TryGetValue(m.AwayTeamName, out var away))
                continue;

            var hs = m.HomeScore!.Value;
            var as_ = m.AwayScore!.Value;
            home[0]++; away[0]++;
            home[4] += hs; home[5] += as_;
            away[4] += as_; away[5] += hs;

            if (hs > as_) { home[1]++; home[6] += 3; away[3]++; }
            else if (as_ > hs) { away[1]++; away[6] += 3; home[3]++; }
            else { home[2]++; away[2]++; home[6]++; away[6]++; }
        }

        var rows = table.Select(kv => new
        {
            teamName = kv.Key,
            played = kv.Value[0],
            won = kv.Value[1],
            drawn = kv.Value[2],
            lost = kv.Value[3],
            goalsFor = kv.Value[4],
            goalsAgainst = kv.Value[5],
            goalDifference = kv.Value[4] - kv.Value[5],
            points = kv.Value[6]
        })
        .OrderByDescending(r => r.points)
        .ThenByDescending(r => r.goalDifference)
        .ThenByDescending(r => r.goalsFor)
        .ToList();

        return Ok(rows);
    }
}
