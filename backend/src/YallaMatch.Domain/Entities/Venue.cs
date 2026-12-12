using YallaMatch.Domain.Enums;

namespace YallaMatch.Domain.Entities;

/// <summary>
/// Represents a facility / group of courts owned by a specific user (Venue Owner).
/// </summary>
public sealed class Venue
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid OwnerAdminId { get; set; }
    public Admin OwnerAdmin { get; set; } = null!;
    public string Name { get; set; } = "";
    public string? Place { get; set; }
    public string TimeZoneId { get; set; } = "Africa/Cairo";
    public bool IsActive { get; set; } = true;
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
    public List<Court> Courts { get; set; } = [];
    public List<VenueMembership> Memberships { get; set; } = [];
}

/// <summary>
/// Assigns an admin/staff account to a specific Venue with a scoped VenueRole.
/// </summary>
public sealed class VenueMembership
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid VenueId { get; set; }
    public Venue Venue { get; set; } = null!;
    public Guid AdminId { get; set; }
    public Admin Admin { get; set; } = null!;
    public VenueRole Role { get; set; }
    public bool IsActive { get; set; } = true;
    public Guid AssignedByAdminId { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}
