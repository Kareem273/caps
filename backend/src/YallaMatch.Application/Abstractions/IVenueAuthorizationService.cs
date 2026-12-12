using System.Security.Claims;
using YallaMatch.Contracts;
using YallaMatch.Domain.Enums;

namespace YallaMatch.Application.Abstractions;

public interface IVenueAuthorizationService
{
    ClaimsPrincipal? User { get; }
    bool IsSuperAdmin();
    Guid? GetCallerAdminId();
    string GetCallerEmail();
    string GetCallerRoleLabel();
    Task<bool> HasVenuePermissionAsync(Guid venueId, VenuePermission permission, CancellationToken ct = default);
    Task<bool> HasVenuePermissionForUserAsync(Guid adminId, Guid venueId, VenuePermission permission, CancellationToken ct = default);
    Task<bool> HasCourtPermissionAsync(Guid courtId, VenuePermission permission, CancellationToken ct = default);
    Task<List<Guid>?> GetAccessibleCourtIdsAsync(VenuePermission permission, CancellationToken ct = default);
    Task<Guid?> ResolveDefaultWritableVenueIdAsync(VenuePermission permission, CancellationToken ct = default);
    Task<(List<VenueSummaryDto> Venues, List<string> MergedPermissions)> GetCallerVenuesAsync(Guid adminId, UserRole platformRole, CancellationToken ct = default);
}
