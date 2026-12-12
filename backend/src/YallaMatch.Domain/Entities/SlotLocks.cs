namespace YallaMatch.Domain.Entities;

/// <summary>
/// Discrete 1-hour lock row with composite PK (CourtId, Date, Hour).
/// Guarantees zero overlapping reservations or slot blocks at the storage engine level.
/// </summary>
public sealed class CourtSlotUnit
{
    public Guid CourtId { get; set; }
    public string Date { get; set; } = "";
    public int Hour { get; set; }
    public string AllocationType { get; set; } = "";
    public Guid OwnerId { get; set; }
    public DateTimeOffset? HoldExpiresAtUtc { get; set; }
}

public sealed class CourtScheduleVersion
{
    public Guid CourtId { get; set; }
    public string Date { get; set; } = "";
    public long Version { get; set; }
    public DateTimeOffset UpdatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class OutboxMessage
{
    public long Id { get; set; }
    public string EventType { get; set; } = "";
    public string GroupKey { get; set; } = "";
    public string PayloadJson { get; set; } = "";
    public DateTimeOffset OccurredAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? ProcessedAtUtc { get; set; }
    public int RetryCount { get; set; }
}
