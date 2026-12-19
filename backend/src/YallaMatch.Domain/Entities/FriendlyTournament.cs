using YallaMatch.Domain.Enums;

namespace YallaMatch.Domain.Entities;

public sealed class FriendlyTournament
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid? VenueId { get; set; }
    public Guid CourtId { get; set; }
    public Court Court { get; set; } = null!;
    public Guid? OrganizerCustomerId { get; set; }
    public string OrganizerSessionId { get; set; } = "";
    public string Title { get; set; } = "";
    public CourtSportType SportType { get; set; } = CourtSportType.Football;
    public string Format { get; set; } = "League (Round Robin)";
    public string Level { get; set; } = "All levels";
    public string MatchDays { get; set; } = "Single Day";
    public string SchedulingMode { get; set; } = "AllAtOnce";
    public int DurationDays { get; set; } = 1;
    public string Date { get; set; } = "";
    public string EndDate { get; set; } = "";
    public int FromHour { get; set; }
    public int ToHour { get; set; }
    public decimal CourtBookingPrice { get; set; }
    public decimal TeamShareAmount { get; set; }
    public decimal ActivationFeeAmount { get; set; } = 100m;
    public PaymentStatus ActivationPaymentStatus { get; set; } = PaymentStatus.NotUploaded;
    public string? ActivationScreenshotPath { get; set; }
    public string? ActivationRejectionReason { get; set; }
    public DateTimeOffset? ActivationUploadedAtUtc { get; set; }
    public DateTimeOffset? ActivationReviewedAtUtc { get; set; }
    public int MaxTeams { get; set; } = 8;
    public FriendlyTournamentStatus Status { get; set; } = FriendlyTournamentStatus.Open;
    public DateTimeOffset RegistrationDeadlineUtc { get; set; }
    public DateTimeOffset PaymentDeadlineUtc { get; set; }
    public string? CancellationReason { get; set; }
    public bool IsYallaMatchHosted { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public ICollection<TournamentTeam> Teams { get; set; } = new List<TournamentTeam>();
    public ICollection<TournamentMatch> Matches { get; set; } = new List<TournamentMatch>();
}
