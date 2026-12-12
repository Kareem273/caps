using YallaMatch.Domain.Enums;

namespace YallaMatch.Domain.Entities;

public sealed class TournamentTeam
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid TournamentId { get; set; }
    public FriendlyTournament Tournament { get; set; } = null!;
    public Guid? CustomerId { get; set; }
    public Customer? Customer { get; set; }
    public string CustomerSessionId { get; set; } = "";
    public string TeamName { get; set; } = "";
    public string? CaptainName { get; set; }
    public string? CaptainPhone { get; set; }
    public decimal AmountDue { get; set; }
    public TournamentTeamStatus Status { get; set; } = TournamentTeamStatus.AwaitingPaymentScreenshot;
    public PaymentStatus PaymentStatus { get; set; } = PaymentStatus.NotUploaded;
    public string? ScreenshotPath { get; set; }
    public string? RejectionReason { get; set; }
    public string? QrToken { get; set; }
    public string? TrackingCode { get; set; }
    public DateTimeOffset JoinedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? UploadedAtUtc { get; set; }
    public DateTimeOffset? ReviewedAtUtc { get; set; }
}
