using YallaMatch.Domain.Enums;

namespace YallaMatch.Domain.Entities;

public sealed class OpenMatchPlayer
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid OpenMatchId { get; set; }
    public OpenMatch OpenMatch { get; set; } = null!;
    public Guid? CustomerId { get; set; }
    public Customer? Customer { get; set; }
    public string CustomerSessionId { get; set; } = "";
    public string PlayerName { get; set; } = "";
    public string? PlayerPhone { get; set; }
    public decimal AmountDue { get; set; }
    public PaymentStatus PaymentStatus { get; set; } = PaymentStatus.NotUploaded;
    public string? ScreenshotPath { get; set; }
    public string? RejectionReason { get; set; }
    public string? QrToken { get; set; }
    public string? TrackingCode { get; set; }
    public string AssignedTeam { get; set; } = "TeamA";
    public bool IsWithdrawn { get; set; }
    public DateTimeOffset? NotifiedForPaymentAtUtc { get; set; }
    public DateTimeOffset JoinedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? UploadedAtUtc { get; set; }
    public DateTimeOffset? ReviewedAtUtc { get; set; }
}
