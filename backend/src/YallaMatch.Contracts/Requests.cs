using YallaMatch.Domain.Enums;

namespace YallaMatch.Contracts;

public sealed record LoginRequest(string Email, string Password);

public sealed record CustomerLoginRequest(string Email, string Password);

public sealed record CustomerRegisterRequest(
    string Name,
    string Phone,
    string Email,
    string Password,
    string? Gender = null);

public sealed record RegisterOwnerRequest(
    string Email,
    string Password,
    string VenueName,
    string? Place,
    string? TimeZoneId);

public sealed record CreateCourtRequest(
    string Name,
    string Place,
    decimal Price,
    string? LocationUrl,
    string? PaymentPhone,
    long? ManagerAccountId,
    CourtSportType SportType = CourtSportType.Football,
    Guid? VenueId = null);

public sealed record CreateReservationRequest(
    Guid CourtId,
    string Date,
    int FromHour,
    int ToHour,
    string? CustomerName,
    string? CustomerPhone,
    bool IsRecorded = false);

public sealed record CreateOfflineReservationRequest(
    Guid CourtId,
    string Date,
    int FromHour,
    int ToHour,
    string? CustomerName,
    string? CustomerPhone,
    bool IsRecorded = false);

public sealed record ManageCourtSlotRequest(
    string Date,
    int FromHour,
    int ToHour,
    string? Reason);

public sealed record CancelReservationRequest(string? Reason);

public sealed record ProcessRefundRequest(string? Reason);

public sealed record RejectPaymentRequest(string Reason);

public sealed record UpdateReservationCustomerRequest(string? CustomerName, string? CustomerPhone);

public sealed record QrRequest(string QrToken);

public sealed record CreateVenueRequest(
    string Name,
    string? Place,
    string? TimeZoneId);

public sealed record AssignVenueStaffRequest(
    string Email,
    string? Password,
    string VenueRole);

public sealed record UpsertTournamentMatchRequest(
    Guid? MatchId,
    int RoundNumber,
    string MatchLabel,
    string HomeTeamName,
    string AwayTeamName,
    string Date,
    int FromHour,
    int ToHour,
    bool IsScheduled = true);

public sealed record CreateFriendlyTournamentRequest(
    Guid CourtId,
    string Title,
    string? Format,
    string? Level,
    string? MatchDays,
    string? SchedulingMode,
    int DurationDays,
    string Date,
    int FromHour,
    int ToHour,
    int MaxTeams,
    string? TeamName,
    string? CaptainName,
    string? CaptainPhone,
    IReadOnlyList<UpsertTournamentMatchRequest>? Matches = null);

public sealed record JoinFriendlyTournamentRequest(
    string TeamName,
    string? CaptainName,
    string? CaptainPhone);

public sealed record CreateOpenMatchRequest(
    Guid CourtId,
    string Title,
    string Date,
    int FromHour,
    int ToHour,
    int MaxPlayers,
    string? PlayerName,
    string? PlayerPhone);

public sealed record JoinOpenMatchRequest(
    string? PlayerName,
    string? PlayerPhone);
