using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Infrastructure.Realtime;
using YallaMatch.Infrastructure.Security;

namespace YallaMatch.Api.Controllers;

[ApiController]
public sealed class NotificationsController(
    YallaMatchDbContext db,
    IHubContext<ScheduleHub>? hub = null) : ControllerBase
{
    public sealed record BroadcastNotificationRequest(
        string Title,
        string Body,
        string TargetRole = "Customer",
        string? Type = "ANNOUNCEMENT");

    [HttpGet("api/notifications")]
    public async Task<IActionResult> GetMyNotifications([FromQuery] int limit = 50, CancellationToken ct = default)
    {
        if (!TryResolveActor(out var userId, out var sessionHash))
            return Unauthorized(new { error = "Authentication or customer session is required." });

        limit = Math.Clamp(limit, 1, 100);

        var query = db.AppNotifications.AsNoTracking().Where(n =>
            (userId.HasValue && n.RecipientUserId == userId.Value) ||
            (!string.IsNullOrEmpty(sessionHash) && n.RecipientSessionId == sessionHash));

        var unreadCount = await query.CountAsync(n => !n.IsRead, ct);
        var items = await query
            .OrderByDescending(n => n.CreatedAtUtc)
            .Take(limit)
            .Select(n => new
            {
                n.Id,
                n.Type,
                n.Title,
                n.Body,
                n.ReferenceId,
                n.IsRead,
                n.CreatedAtUtc,
                n.ReadAtUtc
            })
            .ToListAsync(ct);

        return Ok(new { unreadCount, items });
    }

    [HttpPost("api/notifications/{id:guid}/read")]
    public async Task<IActionResult> MarkRead(Guid id, CancellationToken ct = default)
    {
        if (!TryResolveActor(out var userId, out var sessionHash))
            return Unauthorized(new { error = "Authentication or customer session is required." });

        var notification = await db.AppNotifications.FirstOrDefaultAsync(n =>
            n.Id == id &&
            ((userId.HasValue && n.RecipientUserId == userId.Value) ||
             (!string.IsNullOrEmpty(sessionHash) && n.RecipientSessionId == sessionHash)), ct);

        if (notification is null)
            return NotFound(new { error = "Notification not found." });

        if (!notification.IsRead)
        {
            notification.IsRead = true;
            notification.ReadAtUtc = DateTimeOffset.UtcNow;
            await db.SaveChangesAsync(ct);
        }

        return Ok(new { notification.Id, notification.IsRead, notification.ReadAtUtc });
    }

    [HttpPost("api/notifications/read-all")]
    public async Task<IActionResult> MarkAllRead(CancellationToken ct = default)
    {
        if (!TryResolveActor(out var userId, out var sessionHash))
            return Unauthorized(new { error = "Authentication or customer session is required." });

        var unread = await db.AppNotifications
            .Where(n =>
                !n.IsRead &&
                ((userId.HasValue && n.RecipientUserId == userId.Value) ||
                 (!string.IsNullOrEmpty(sessionHash) && n.RecipientSessionId == sessionHash)))
            .ToListAsync(ct);

        var now = DateTimeOffset.UtcNow;
        foreach (var n in unread)
        {
            n.IsRead = true;
            n.ReadAtUtc = now;
        }

        if (unread.Count > 0)
            await db.SaveChangesAsync(ct);

        return Ok(new { markedCount = unread.Count });
    }

    [Authorize(Roles = "SuperAdmin,Staff")]
    [HttpGet("api/company-dashboard/notifications/recent")]
    public async Task<IActionResult> GetRecentCompanyNotifications([FromQuery] int limit = 50, CancellationToken ct = default)
    {
        limit = Math.Clamp(limit, 1, 100);
        var items = await db.AppNotifications
            .AsNoTracking()
            .OrderByDescending(n => n.CreatedAtUtc)
            .Take(limit)
            .Select(n => new
            {
                n.Id,
                n.RecipientUserId,
                n.Type,
                n.Title,
                n.Body,
                n.ReferenceId,
                n.IsRead,
                n.CreatedAtUtc
            })
            .ToListAsync(ct);

        return Ok(new { items });
    }

    [Authorize(Roles = "SuperAdmin,Staff")]
    [HttpPost("api/company-dashboard/notifications/broadcast")]
    public async Task<IActionResult> Broadcast([FromBody] BroadcastNotificationRequest request, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(request.Title) || string.IsNullOrWhiteSpace(request.Body))
            return BadRequest(new { error = "Title and Body are required." });

        var targetNormalized = (request.TargetRole ?? "Customer").Trim();
        List<Guid> recipientIds;

        if (string.Equals(targetNormalized, "Customer", StringComparison.OrdinalIgnoreCase))
        {
            recipientIds = await db.Customers.AsNoTracking()
                .Select(c => c.Id)
                .ToListAsync(ct);
        }
        else if (string.Equals(targetNormalized, "Referee", StringComparison.OrdinalIgnoreCase))
        {
            recipientIds = await db.RefereeProfiles.AsNoTracking()
                .Where(r => r.IsActive)
                .Select(r => r.SubjectId)
                .ToListAsync(ct);
        }
        else if (string.Equals(targetNormalized, "All", StringComparison.OrdinalIgnoreCase))
        {
            var customerIds = await db.Customers.AsNoTracking()
                .Select(c => c.Id)
                .ToListAsync(ct);
            var refereeIds = await db.RefereeProfiles.AsNoTracking()
                .Where(r => r.IsActive)
                .Select(r => r.SubjectId)
                .ToListAsync(ct);
            recipientIds = customerIds.Concat(refereeIds).Distinct().ToList();
        }
        else
        {
            return BadRequest(new { error = "TargetRole must be Customer, Referee, or All." });
        }
        var notifType = string.IsNullOrWhiteSpace(request.Type) ? "ANNOUNCEMENT" : request.Type.Trim().ToUpperInvariant();
        var title = request.Title.Trim();
        var body = request.Body.Trim();
        var now = DateTimeOffset.UtcNow;

        var notifications = recipientIds.Select(uid => new AppNotification
        {
            RecipientUserId = uid,
            Type = notifType,
            Title = title,
            Body = body,
            CreatedAtUtc = now
        }).ToList();

        if (notifications.Count > 0)
        {
            db.AppNotifications.AddRange(notifications);
            await db.SaveChangesAsync(ct);

            if (hub is not null)
            {
                foreach (var n in notifications)
                {
                    await hub.Clients.Group($"user:{n.RecipientUserId:N}").SendAsync("NotificationReceived", new
                    {
                        n.Id,
                        n.Type,
                        n.Title,
                        n.Body,
                        n.ReferenceId,
                        n.IsRead,
                        n.CreatedAtUtc
                    }, ct);
                }
            }
        }

        return Ok(new
        {
            sentCount = notifications.Count,
            targetRole = targetNormalized,
            title,
            type = notifType
        });
    }

    private bool TryResolveActor(out Guid? userId, out string? sessionHash)
    {
        userId = null;
        sessionHash = null;

        if (CustomerSessions.TryResolveActor(Request, User, out var resolvedSessionHash, out var resolvedCustomerId))
        {
            userId = resolvedCustomerId;
            sessionHash = resolvedSessionHash;
            return true;
        }

        var sub = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        if (Guid.TryParse(sub, out var parsedUserId))
        {
            userId = parsedUserId;
            return true;
        }

        return false;
    }
}
