using YallaMatch.Domain.Enums;

namespace YallaMatch.Domain.Entities;

public sealed class OpenMatch
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid? VenueId { get; set; }
    public Guid CourtId { get; set; }
    public Court Court { get; set; } = null!;
    public Guid? HostCustomerId { get; set; }
    public string HostSessionId { get; set; } = "";
    public string Title { get; set; } = "";
    public CourtSportType SportType { get; set; } = CourtSportType.Football;
    public string Date { get; set; } = "";
    public int FromHour { get; set; }
    public int ToHour { get; set; }
    public decimal CourtBookingPrice { get; set; }
    public decimal PerPlayerPrice { get; set; }
    public int MaxPlayers { get; set; } = 10;
    public OpenMatchStatus Status { get; set; } = OpenMatchStatus.Open;
    public DateTimeOffset FillDeadlineUtc { get; set; }
    public DateTimeOffset? FilledAtUtc { get; set; }
    public string? CancellationReason { get; set; }
    public Guid? TemplateId { get; set; }
    public bool IsRecorded { get; set; }
    public bool IsLadiesOnly { get; set; }
    public long Version { get; set; } = 1;
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public ICollection<OpenMatchPlayer> Players { get; set; } = new List<OpenMatchPlayer>();
}
