using YallaMatch.Domain.Enums;
using YallaMatch.Domain.Legacy;

namespace YallaMatch.Domain.Entities;

public sealed class Admin
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Email { get; set; } = "";
    public bool IsActive { get; set; } = true;
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

