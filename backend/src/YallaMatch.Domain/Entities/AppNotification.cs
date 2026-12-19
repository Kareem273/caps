namespace YallaMatch.Domain.Entities;

public sealed class AppNotification
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid? RecipientUserId { get; set; }
    public string? RecipientSessionId { get; set; }
    public string Type { get; set; } = "";
    public string Title { get; set; } = "";
    public string Body { get; set; } = "";
    public string? ReferenceId { get; set; }
    public bool IsRead { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? ReadAtUtc { get; set; }
}
