using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Application.Abstractions;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;

using YallaMatch.Infrastructure.Security;


namespace YallaMatch.Infrastructure.Realtime;

/// <summary>
/// Server-authoritative SignalR hub.
/// Accepts authenticated Admin/Owner JWT connections (full court + venue rooms) and
/// validated customer sessions (read-only public court availability rooms).
/// Zero client-callable broadcast or mutation methods exist.
/// </summary>
public class ScheduleHub(YallaMatchDbContext db, IVenueAuthorizationService auth) : Hub
{
    public override async Task OnConnectedAsync()
    {
        var httpContext = Context.GetHttpContext();
        var isJwtAuthenticated = Context.User?.Identity?.IsAuthenticated == true;
        string? sessionHash = null;
        var hasValidCustomerSession = httpContext is not null &&
            CustomerSessions.TryGetHashFromHeaderOrQuery(httpContext.Request, out sessionHash);

        if (!isJwtAuthenticated && !hasValidCustomerSession)
        {
            Context.Abort();
            return;
        }

        var sub = Context.User?.FindFirstValue(ClaimTypes.NameIdentifier) ?? Context.User?.FindFirstValue("sub");
        if (Guid.TryParse(sub, out var userId))
        {
            await Groups.AddToGroupAsync(Context.ConnectionId, $"user:{userId:N}", Context.ConnectionAborted);
        }
        if (!string.IsNullOrEmpty(sessionHash))
        {
            await Groups.AddToGroupAsync(Context.ConnectionId, $"session:{sessionHash}", Context.ConnectionAborted);
        }

        await base.OnConnectedAsync();
    }

    public async Task JoinCourtRoom(string courtId, string date)
    {
        if (!Guid.TryParse(courtId, out var parsedCourtId) ||
            !DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _))
        {
            throw new HubException("Invalid courtId or date (expected yyyy-MM-dd).");
        }

        var exists = await db.Courts.AsNoTracking().AnyAsync(c => c.Id == parsedCourtId && c.IsActive);
        if (!exists)
        {
            throw new HubException("Court not found or inactive.");
        }

        await Groups.AddToGroupAsync(Context.ConnectionId, CourtGroup(parsedCourtId, date), Context.ConnectionAborted);
    }

    public Task LeaveCourtRoom(string courtId, string date)
    {
        if (!Guid.TryParse(courtId, out var parsedCourtId) ||
            !DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _))
        {
            throw new HubException("Invalid courtId or date (expected yyyy-MM-dd).");
        }

        return Groups.RemoveFromGroupAsync(Context.ConnectionId, CourtGroup(parsedCourtId, date), Context.ConnectionAborted);
    }

    public async Task JoinVenueRoom(string venueId, string date)
    {
        if (Context.User?.Identity?.IsAuthenticated != true)
        {
            throw new HubException("Admin authentication required for venue rooms.");
        }

        if (!Guid.TryParse(venueId, out var parsedVenueId) ||
            !DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _))
        {
            throw new HubException("Invalid venueId or date (expected yyyy-MM-dd).");
        }

        var role = Context.User.FindFirst(ClaimTypes.Role)?.Value ?? Context.User.FindFirst("role")?.Value;
        var isSuperAdmin = string.Equals(role, nameof(UserRole.SuperAdmin), StringComparison.OrdinalIgnoreCase);
        if (!isSuperAdmin)
        {
            var sub = Context.User.FindFirst(ClaimTypes.NameIdentifier)?.Value ?? Context.User.FindFirst("sub")?.Value;
            if (!Guid.TryParse(sub, out var adminId) ||
                !await auth.HasVenuePermissionForUserAsync(adminId, parsedVenueId, VenuePermission.ViewDashboard, Context.ConnectionAborted))
            {
                throw new HubException("Not authorized to subscribe to venue staff updates.");
            }
        }

        await Groups.AddToGroupAsync(Context.ConnectionId, VenueGroup(parsedVenueId, date), Context.ConnectionAborted);
    }

    public Task LeaveVenueRoom(string venueId, string date)
    {
        if (!Guid.TryParse(venueId, out var parsedVenueId) ||
            !DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _))
        {
            throw new HubException("Invalid venueId or date (expected yyyy-MM-dd).");
        }

        return Groups.RemoveFromGroupAsync(Context.ConnectionId, VenueGroup(parsedVenueId, date), Context.ConnectionAborted);
    }

    public static string CourtGroup(Guid courtId, string date) => $"court:{courtId}:{date}";
    public static string VenueGroup(Guid venueId, string date) => $"venue:{venueId}:{date}";
}

