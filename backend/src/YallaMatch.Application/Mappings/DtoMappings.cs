using YallaMatch.Contracts;
using YallaMatch.Domain.Entities;

namespace YallaMatch.Application.Mappings;

public static class DtoMappings
{
    public static ReservationDto ToDto(this Reservation reservation) => new(
        reservation.Id,
        reservation.CourtId,
        reservation.Court?.Name,
        reservation.Court?.PaymentPhone,
        reservation.CustomerSessionId,
        reservation.CustomerName,
        reservation.CustomerPhone,
        reservation.Date,
        reservation.FromHour,
        reservation.ToHour,
        reservation.Price,
        reservation.Source.ToString(),
        reservation.Status.ToString(),
        reservation.PaymentStatus.ToString(),
        reservation.QrToken,
        reservation.TrackingCode,
        reservation.PaymentConfirmation is null ? null : $"/api/admin/reservations/{reservation.Id}/payment-screenshot",
        reservation.CreatedAtUtc,
        reservation.RejectionReason,
        reservation.IsRecorded);

    public static CustomerReservationDto ToCustomerDto(this Reservation reservation) => new(
        reservation.Id,
        reservation.CourtId,
        reservation.Court?.Name,
        reservation.Court?.PaymentPhone,
        reservation.CustomerName,
        reservation.CustomerPhone,
        reservation.Date,
        reservation.FromHour,
        reservation.ToHour,
        reservation.Price,
        reservation.Source.ToString(),
        reservation.Status.ToString(),
        reservation.PaymentStatus.ToString(),
        reservation.QrToken,
        reservation.TrackingCode,
        reservation.PaymentConfirmation is not null,
        reservation.CreatedAtUtc,
        reservation.RejectionReason,
        reservation.IsRecorded);

    public static RefundDto ToDto(this RefundRecord refund) => new(
        refund.Id,
        refund.ReservationId,
        refund.Reservation.Court?.Name,
        refund.Reservation.CustomerName,
        refund.Reservation.CustomerPhone,
        refund.Reservation.Date,
        refund.Reservation.FromHour,
        refund.Reservation.ToHour,
        refund.Amount,
        refund.Reason,
        refund.RefundedAtUtc);

    public static AuditLogDto ToDto(this AuditLog log) => new(
        log.Id,
        log.Timestamp,
        log.AdminEmail,
        log.AdminRole,
        log.Action,
        log.Details,
        log.Category);

    public static TournamentTeamDto ToDto(
        this TournamentTeam team,
        bool includeScreenshotUrl = false,
        bool matchScheduled = false) => new(
        team.Id,
        team.TournamentId,
        team.TeamName,
        team.CaptainName,
        team.CaptainPhone,
        team.AmountDue,
        team.Status.ToString(),
        team.PaymentStatus.ToString(),
        !string.IsNullOrWhiteSpace(team.ScreenshotPath),
        includeScreenshotUrl && !string.IsNullOrWhiteSpace(team.ScreenshotPath)
            ? $"/api/admin/tournament-teams/{team.Id}/payment-screenshot"
            : null,
        team.QrToken,
        team.TrackingCode,
        team.RejectionReason,
        matchScheduled,
        team.JoinedAtUtc);

    public static TournamentMatchDto ToDto(this TournamentMatch match) => new(
        match.Id,
        match.TournamentId,
        match.RoundNumber,
        match.MatchLabel,
        match.HomeTeamName,
        match.AwayTeamName,
        match.Date,
        match.FromHour,
        match.ToHour,
        match.IsScheduled);

    public static FriendlyTournamentDto ToDto(
        this FriendlyTournament tournament,
        TournamentTeam? myTeam = null,
        bool isOrganizer = false,
        bool includeActivationScreenshotUrl = false)
    {
        var hasSchedule = tournament.Matches.Any(m => m.IsScheduled);

        var activeTeams = tournament.Teams
            .Where(t => t.Status != Domain.Enums.TournamentTeamStatus.Withdrawn && t.Status != Domain.Enums.TournamentTeamStatus.Rejected)
            .OrderBy(t => t.JoinedAtUtc)
            .Select(t => t.ToDto(matchScheduled: hasSchedule))
            .ToList();

        var matches = tournament.Matches
            .OrderBy(m => m.RoundNumber)
            .ThenBy(m => m.Date)
            .ThenBy(m => m.FromHour)
            .Select(m => m.ToDto())
            .ToList();

        return new FriendlyTournamentDto(
            tournament.Id,
            tournament.CourtId,
            tournament.Court?.Name ?? "",
            tournament.Court?.Place ?? "",
            tournament.Court?.PaymentPhone,
            tournament.Title,
            tournament.SportType.ToString(),
            tournament.Format,
            tournament.Level,
            tournament.MatchDays,
            tournament.SchedulingMode,
            tournament.DurationDays,
            tournament.Date,
            string.IsNullOrWhiteSpace(tournament.EndDate) ? tournament.Date : tournament.EndDate,
            tournament.FromHour,
            tournament.ToHour,
            tournament.CourtBookingPrice,
            tournament.TeamShareAmount,
            tournament.ActivationFeeAmount,
            tournament.ActivationPaymentStatus.ToString(),
            !string.IsNullOrWhiteSpace(tournament.ActivationScreenshotPath),
            includeActivationScreenshotUrl && !string.IsNullOrWhiteSpace(tournament.ActivationScreenshotPath)
                ? $"/api/admin/tournaments/{tournament.Id}/activation-screenshot"
                : null,
            tournament.ActivationRejectionReason,
            activeTeams.Count,
            tournament.MaxTeams,
            tournament.Status.ToString(),
            tournament.RegistrationDeadlineUtc,
            tournament.PaymentDeadlineUtc,
            tournament.CancellationReason,
            tournament.CreatedAtUtc,
            isOrganizer,
            myTeam is null ? null : myTeam.ToDto(matchScheduled: hasSchedule),
            activeTeams,
            matches);
    }

    public static OpenMatchPlayerDto ToDto(this OpenMatchPlayer player, bool includeScreenshotUrl = false) => new(
        player.Id,
        player.OpenMatchId,
        player.PlayerName,
        player.PlayerPhone,
        player.AmountDue,
        player.PaymentStatus.ToString(),
        !string.IsNullOrWhiteSpace(player.ScreenshotPath),
        includeScreenshotUrl && !string.IsNullOrWhiteSpace(player.ScreenshotPath)
            ? $"/api/admin/open-match-players/{player.Id}/payment-screenshot"
            : null,
        player.QrToken,
        player.TrackingCode,
        player.RejectionReason,
        player.NotifiedForPaymentAtUtc,
        player.JoinedAtUtc);

    public static OpenMatchDto ToDto(this OpenMatch match, OpenMatchPlayer? myPlayer = null)
    {
        var activePlayers = match.Players
            .Where(p => !p.IsWithdrawn)
            .OrderBy(p => p.JoinedAtUtc)
            .Select(p => p.ToDto())
            .ToList();

        return new OpenMatchDto(
            match.Id,
            match.CourtId,
            match.Court?.Name ?? "",
            match.Court?.Place ?? "",
            match.Court?.PaymentPhone,
            match.Title,
            match.SportType.ToString(),
            match.Date,
            match.FromHour,
            match.ToHour,
            match.CourtBookingPrice,
            match.PerPlayerPrice,
            activePlayers.Count,
            match.MaxPlayers,
            match.Status.ToString(),
            match.FillDeadlineUtc,
            match.FilledAtUtc,
            match.CancellationReason,
            match.CreatedAtUtc,
            myPlayer?.ToDto(),
            activePlayers,
            IsRecorded: match.IsRecorded,
            IsLadiesOnly: match.IsLadiesOnly);
    }
}
