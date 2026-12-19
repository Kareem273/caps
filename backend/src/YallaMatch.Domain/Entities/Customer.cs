using YallaMatch.Domain.Enums;
using YallaMatch.Domain.Legacy;

namespace YallaMatch.Domain.Entities;

public sealed class Customer
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string? Name { get; set; }
    public string? Phone { get; set; }
    public string? Email { get; set; }
    public string? AvatarPath { get; set; }
    public bool IsEmailVerified { get; set; }
    public string? EmailVerificationCode { get; set; }
    public DateTimeOffset? EmailVerificationExpiresAtUtc { get; set; }
    public string? GoogleSubjectId { get; set; }
    public string? Gender { get; set; }
    public string SessionId { get; set; } = "";
    public List<Reservation> Reservations { get; set; } = [];
}

