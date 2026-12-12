using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Application.Abstractions;
using YallaMatch.Contracts;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;


namespace YallaMatch.Infrastructure.Services;

public sealed class VenueAuthorizationService(YallaMatchDbContext db, IHttpContextAccessor httpAccessor) : IVenueAuthorizationService
{
    public ClaimsPrincipal? User => httpAccessor.HttpContext?.User;

    public bool IsSuperAdmin()
    {
        var role = User?.FindFirst(ClaimTypes.Role)?.Value ?? User?.FindFirst("role")?.Value;
        return string.Equals(role, nameof(UserRole.SuperAdmin), StringComparison.OrdinalIgnoreCase);
    }

    public Guid? GetCallerAdminId()
    {
        var sub = User?.FindFirst(ClaimTypes.NameIdentifier)?.Value
            ?? User?.FindFirst("sub")?.Value;
        return Guid.TryParse(sub, out var id) ? id : null;
    }

    public string GetCallerEmail() =>
        User?.FindFirst(ClaimTypes.Email)?.Value
        ?? User?.FindFirst("email")?.Value
        ?? "system@yallamatch.local";

    public string GetCallerRoleLabel() =>
        User?.FindFirst(ClaimTypes.Role)?.Value
        ?? User?.FindFirst("role")?.Value
        ?? nameof(UserRole.Admin);

    public async Task<bool> HasVenuePermissionAsync(Guid venueId, VenuePermission permission, CancellationToken ct = default)
    {
        if (IsSuperAdmin()) return true;

        var adminId = GetCallerAdminId();
        if (adminId is null) return false;

        return await HasVenuePermissionForUserAsync(adminId.Value, venueId, permission, ct);
    }

    public async Task<bool> HasVenuePermissionForUserAsync(
        Guid adminId,
        Guid venueId,
        VenuePermission permission,
        CancellationToken ct = default)
    {
        var venue = await db.Venues.AsNoTracking().FirstOrDefaultAsync(v => v.Id == venueId && v.IsActive, ct);
        if (venue is null) return false;
        if (venue.OwnerAdminId == adminId) return true;

        var membership = await db.VenueMemberships
            .AsNoTracking()
            .FirstOrDefaultAsync(m => m.VenueId == venueId && m.AdminId == adminId && m.IsActive, ct);

        return membership is not null && VenueRoleMatrix.HasPermission(membership.Role, permission);
    }

    public async Task<bool> HasCourtPermissionAsync(Guid courtId, VenuePermission permission, CancellationToken ct = default)
    {
        if (IsSuperAdmin()) return true;

        var court = await db.Courts.AsNoTracking().FirstOrDefaultAsync(c => c.Id == courtId && c.IsActive, ct);
        if (court is null || court.VenueId is null) return false;

        return await HasVenuePermissionAsync(court.VenueId.Value, permission, ct);
    }

    /// <summary>
    /// Returns null when the caller is SuperAdmin (unrestricted across all venues),
    /// or the concrete list of CourtIds the caller may access for the given permission.
    /// </summary>
    public async Task<List<Guid>?> GetAccessibleCourtIdsAsync(VenuePermission permission, CancellationToken ct = default)
    {
        if (IsSuperAdmin()) return null;

        var adminId = GetCallerAdminId();
        if (adminId is null) return [];

        var ownedVenueIds = await db.Venues
            .AsNoTracking()
            .Where(v => v.IsActive && v.OwnerAdminId == adminId.Value)
            .Select(v => v.Id)
            .ToListAsync(ct);

        var memberships = await db.VenueMemberships
            .AsNoTracking()
            .Where(m => m.AdminId == adminId.Value && m.IsActive)
            .ToListAsync(ct);

        var memberVenueIds = memberships
            .Where(m => VenueRoleMatrix.HasPermission(m.Role, permission))
            .Select(m => m.VenueId);

        var allowedVenueIds = ownedVenueIds.Concat(memberVenueIds).Distinct().ToList();
        if (allowedVenueIds.Count == 0) return [];

        return await db.Courts
            .AsNoTracking()
            .Where(c => c.IsActive && c.VenueId != null && allowedVenueIds.Contains(c.VenueId.Value))
            .Select(c => c.Id)
            .ToListAsync(ct);
    }

    public async Task<Guid?> ResolveDefaultWritableVenueIdAsync(VenuePermission permission, CancellationToken ct = default)
    {
        var adminId = GetCallerAdminId();
        if (adminId is null) return null;

        var ownedVenue = await db.Venues
            .AsNoTracking()
            .Where(v => v.IsActive && v.OwnerAdminId == adminId.Value)
            .Select(v => (Guid?)v.Id)
            .FirstOrDefaultAsync(ct);
        if (ownedVenue is not null) return ownedVenue;

        var memberships = await db.VenueMemberships
            .AsNoTracking()
            .Where(m => m.AdminId == adminId.Value && m.IsActive)
            .ToListAsync(ct);

        var permitted = memberships.FirstOrDefault(m => VenueRoleMatrix.HasPermission(m.Role, permission));
        if (permitted is not null) return permitted.VenueId;

        if (IsSuperAdmin())
        {
            return await db.Venues.AsNoTracking().Where(v => v.IsActive).Select(v => (Guid?)v.Id).FirstOrDefaultAsync(ct);
        }

        return null;
    }

    public async Task<(List<VenueSummaryDto> Venues, List<string> MergedPermissions)> GetCallerVenuesAsync(
        Guid adminId,
        UserRole platformRole,
        CancellationToken ct = default)
    {
        if (platformRole == UserRole.SuperAdmin)
        {
            var allPerms = Enum.GetValues<VenuePermission>().Select(p => p.ToString()).ToArray();
            var allVenues = await db.Venues.AsNoTracking().Where(v => v.IsActive).ToListAsync(ct);
            var list = allVenues.Select(v => new VenueSummaryDto(
                v.Id, v.OwnerAdminId, v.Name, v.Place, v.TimeZoneId, "SuperAdmin", allPerms, v.IsActive)).ToList();
            return (list, [.. allPerms]);
        }

        var owned = await db.Venues
            .AsNoTracking()
            .Where(v => v.IsActive && v.OwnerAdminId == adminId)
            .ToListAsync(ct);

        var memberships = await db.VenueMemberships
            .AsNoTracking()
            .Include(m => m.Venue)
            .Where(m => m.AdminId == adminId && m.IsActive && m.Venue.IsActive)
            .ToListAsync(ct);

        var summaries = new Dictionary<Guid, VenueSummaryDto>();
        foreach (var v in owned)
        {
            var perms = VenueRoleMatrix.GetPermissions(VenueRole.Owner).Select(p => p.ToString()).ToArray();
            summaries[v.Id] = new VenueSummaryDto(v.Id, v.OwnerAdminId, v.Name, v.Place, v.TimeZoneId, nameof(VenueRole.Owner), perms, v.IsActive);
        }

        foreach (var m in memberships)
        {
            if (summaries.ContainsKey(m.VenueId)) continue;
            var perms = VenueRoleMatrix.GetPermissions(m.Role).Select(p => p.ToString()).ToArray();
            summaries[m.VenueId] = new VenueSummaryDto(m.Venue.Id, m.Venue.OwnerAdminId, m.Venue.Name, m.Venue.Place, m.Venue.TimeZoneId, m.Role.ToString(), perms, m.Venue.IsActive);
        }

        var merged = summaries.Values.SelectMany(s => s.Permissions).Distinct().ToList();
        return (summaries.Values.ToList(), merged);
    }
}

