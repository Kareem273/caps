namespace YallaMatch.Domain.Entities;

public enum MatchRecordStatus
{
    Scheduled = 0,
    Finished = 1,
    Cancelled = 2
}

public enum VideoJobStatus
{
    Queued = 0,
    Trimming = 1,
    Uploading = 2,
    Done = 3,
    Failed = 4
}

public sealed class RefereeProfile
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid SubjectId { get; set; }
    public string FullName { get; set; } = "";
    public string Email { get; set; } = "";
    public string Area { get; set; } = "";
    public bool IsActive { get; set; } = true;
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class MatchRecord
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid? ReservationId { get; set; }
    public Guid? OpenMatchId { get; set; }
    public Guid? VenueId { get; set; }
    public Guid CourtId { get; set; }
    public Court Court { get; set; } = null!;
    public string Area { get; set; } = "";
    public string Date { get; set; } = "";
    public int FromHour { get; set; }
    public int ToHour { get; set; }
    public Guid? RefereeUserId { get; set; }
    public MatchRecordStatus Status { get; set; } = MatchRecordStatus.Scheduled;
    public string? WinningTeam { get; set; }
    public Guid? RecordedByUserId { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? FinishedAtUtc { get; set; }
    public ICollection<MatchPlayerStat> Players { get; set; } = new List<MatchPlayerStat>();
    public MatchVideo? Video { get; set; }
}

public sealed class MatchPlayerStat
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid MatchId { get; set; }
    public MatchRecord Match { get; set; } = null!;
    public Guid? CustomerId { get; set; }
    public string? GuestName { get; set; }
    public string Team { get; set; } = "TeamA";
    public int Goals { get; set; }
    public int Assists { get; set; }
    public bool IsWinner { get; set; }
}

public sealed class MatchVideo
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid MatchId { get; set; }
    public MatchRecord Match { get; set; } = null!;
    public string YoutubeUrl { get; set; } = "";
    public string Title { get; set; } = "";
    public int? StartTimeSeconds { get; set; }
    public Guid AddedByUserId { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;

    public static bool IsValidYoutubeUrl(string? url)
    {
        if (string.IsNullOrWhiteSpace(url)) return false;
        if (!Uri.TryCreate(url.Trim(), UriKind.Absolute, out var uri)) return false;
        if (uri.Scheme is not ("https" or "http")) return false;
        var host = uri.Host.ToLowerInvariant();
        return host == "youtube.com" || host.EndsWith(".youtube.com", StringComparison.Ordinal) || host == "youtu.be";
    }
}

public sealed class OpenMatchTemplate
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid CourtId { get; set; }
    public Court Court { get; set; } = null!;
    public Guid? VenueId { get; set; }
    public bool IsEnabled { get; set; }
    public int FromHour { get; set; } = 20;
    public int ToHour { get; set; } = 21;
    public int MaxPlayers { get; set; } = 10;
    public decimal PerPlayerPrice { get; set; } = 60m;
    public int DaysAhead { get; set; } = 7;
    public bool IsRecorded { get; set; }
    public bool IsLadiesOnly { get; set; }
    public string? DaysOfWeekCsv { get; set; }
    public DateTimeOffset UpdatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class VideoUploadJob
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid MatchId { get; set; }
    public string SourceType { get; set; } = "ManualUpload";
    public string LocalFilePath { get; set; } = "";
    public string Title { get; set; } = "";
    public int? StartTimeSeconds { get; set; }
    public int? TrimStartSeconds { get; set; }
    public int? TrimEndSeconds { get; set; }
    public VideoJobStatus Status { get; set; } = VideoJobStatus.Queued;
    public string? YoutubeUrl { get; set; }
    public string? ErrorMessage { get; set; }
    public Guid UploadedByUserId { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? CompletedAtUtc { get; set; }
}
