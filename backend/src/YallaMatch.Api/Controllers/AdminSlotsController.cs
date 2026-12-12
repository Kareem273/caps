using System.Data;
using System.Globalization;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Api.Requests;
using YallaMatch.Contracts;
using YallaMatch.Infrastructure.Persistence;

using YallaMatch.Infrastructure.Security;


namespace YallaMatch.Api.Controllers;

[ApiController]
[Route("api/admin")]
[Authorize(Roles = "SuperAdmin,Admin,CourtOwner")]
public sealed class AdminSlotsController(
    YallaMatchDbContext db,
    IVenueAuthorizationService venueAuth,
    ICourtSlotLockService slotLocks) : ControllerBase
{
    [HttpPost("courts/{courtId:guid}/slots/block")]
    public async Task<IActionResult> BlockSlot(Guid courtId, ManageCourtSlotRequest request)
    {
        if (!IsValidSlot(request.Date, request.FromHour, request.ToHour))
            return BadRequest("Use a valid date and hours from 0 to 23.");

        var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == courtId && c.IsActive);
        if (court is null) return NotFound("Court not found.");
        if (!await venueAuth.HasCourtPermissionAsync(courtId, VenuePermission.ManageSlots)) return Forbid();

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);
        try
        {
            var block = new CourtSlotBlock
            {
                VenueId = court.VenueId,
                CourtId = courtId,
                Date = request.Date,
                FromHour = request.FromHour,
                ToHour = request.ToHour,
                Reason = string.IsNullOrWhiteSpace(request.Reason) ? null : request.Reason.Trim()
            };

            await slotLocks.AcquireSlotsAsync(
                courtId,
                request.Date,
                request.FromHour,
                request.ToHour,
                allocationType: "MaintenanceBlock",
                ownerId: block.Id,
                holdExpiresAtUtc: null,
                broadcastStatus: "Blocked",
                reason: block.Reason ?? "Maintenance / Private block");

            db.CourtSlotBlocks.Add(block);

            db.AuditLogs.Add(new AuditLog
            {
                VenueId = court.VenueId,
                AdminEmail = venueAuth.GetCallerEmail(),
                AdminRole = venueAuth.GetCallerRoleLabel(),
                Action = "إغلاق فترة ملعب (Slot Block)",
                Details = $"تم إغلاق فترة الملعب {court.Name} لتاريخ {request.Date} من الساعة {request.FromHour}:00 إلى {request.ToHour}:00. السبب: {block.Reason ?? "صيانة / حجز خاص"}",
                Category = "Schedule",
                Timestamp = DateTimeOffset.UtcNow
            });

            await db.SaveChangesAsync();
            await transaction.CommitAsync();
            return Created($"/api/admin/courts/{courtId}/slots/block/{block.Id}", block);
        }
        catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
        {
            await transaction.RollbackAsync();
            return Conflict("A reservation or block already exists in this slot.");
        }
    }

    [HttpDelete("courts/{courtId:guid}/slots/block")]
    public async Task<IActionResult> UnblockSlot(Guid courtId, [FromQuery] string date, [FromQuery] int hour)
    {
        if (!DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _) || hour is < 0 or > 23)
            return BadRequest("Use a valid date and hour from 0 to 23.");

        if (!await venueAuth.HasCourtPermissionAsync(courtId, VenuePermission.ManageSlots)) return Forbid();

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);

        var blocks = await db.CourtSlotBlocks
            .Where(s => s.CourtId == courtId && s.Date == date && s.FromHour <= hour && s.ToHour >= hour)
            .ToListAsync();
        if (blocks.Count == 0) return NotFound("Slot block not found.");

        var court = await db.Courts.AsNoTracking().FirstOrDefaultAsync(c => c.Id == courtId);

        foreach (var block in blocks)
        {
            await slotLocks.ReleaseSlotsAsync(block.Id, courtId, date, block.FromHour, block.ToHour, "Slot unblocked");
        }

        db.CourtSlotBlocks.RemoveRange(blocks);

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = court?.VenueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "إلغاء إغلاق فترة ملعب (Slot Unblock)",
            Details = $"تم إلغاء إغلاق وإعادة إتاحة فترة الملعب لتاريخ {date} الساعة {hour}:00.",
            Category = "Schedule",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        await transaction.CommitAsync();
        return NoContent();
    }

    [HttpPost("reservations/offline")]
    public async Task<IActionResult> CreateOfflineReservation(CreateOfflineReservationRequest request)
    {
        if (!IsValidSlot(request.Date, request.FromHour, request.ToHour))
            return BadRequest("Use a valid date and hours from 0 to 23.");
        if (IsExpiredSlot(request.Date, request.FromHour))
            return Conflict("Selected time has already started.");
        if (string.IsNullOrWhiteSpace(request.CustomerPhone))
            return BadRequest("Customer phone is required for offline bookings.");

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);
        try
        {
            var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == request.CourtId && c.IsActive);
            if (court is null) return NotFound("Court not found.");
            if (!await venueAuth.HasCourtPermissionAsync(court.Id, VenuePermission.ManageSlots)) return Forbid();

            var duration = request.ToHour - request.FromHour + 1;
            var reservation = new Reservation
            {
                VenueId = court.VenueId,
                CourtId = court.Id,
                CustomerSessionId = $"offline-{Guid.NewGuid():N}",
                CustomerName = string.IsNullOrWhiteSpace(request.CustomerName) ? "Walk-in customer" : request.CustomerName.Trim(),
                CustomerPhone = request.CustomerPhone.Trim(),
                Date = request.Date,
                FromHour = request.FromHour,
                ToHour = request.ToHour,
                Price = court.Price * duration,
                Source = BookingSource.Offline,
                Status = ReservationStatus.Confirmed,
                PaymentStatus = PaymentStatus.Approved,
                TrackingCode = Codes.NewTrackingCode()
            };
            reservation.QrToken = Codes.NewQrToken(reservation.Id);

            await slotLocks.AcquireSlotsAsync(
                court.Id,
                request.Date,
                request.FromHour,
                request.ToHour,
                allocationType: "OfflineBooking",
                ownerId: reservation.Id,
                holdExpiresAtUtc: null,
                broadcastStatus: "Booked",
                reason: "Walk-in booking");

            db.Reservations.Add(reservation);

            db.AuditLogs.Add(new AuditLog
            {
                VenueId = court.VenueId,
                AdminEmail = venueAuth.GetCallerEmail(),
                AdminRole = venueAuth.GetCallerRoleLabel(),
                Action = "حجز مباشر في الملعب (Walk-in)",
                Details = $"قام المشرف بتسجيل حجز يدوي مباشر للاعب {reservation.CustomerName} ({reservation.CustomerPhone}) على ملعب {court.Name} لتاريخ {reservation.Date} ({reservation.FromHour}:00-{reservation.ToHour}:00).",
                Category = "Reservation",
                Timestamp = DateTimeOffset.UtcNow
            });

            await db.SaveChangesAsync();
            await transaction.CommitAsync();

            reservation.Court = court;
            return Created($"/api/reservations/{reservation.Id}", reservation.ToDto());
        }
        catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
        {
            await transaction.RollbackAsync();
            return Conflict("A reservation or block already exists in this slot.");
        }
    }

    private static bool IsValidSlot(string date, int fromHour, int toHour) =>
        DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _) &&
        fromHour is >= 0 and <= 23 && toHour >= fromHour && toHour <= 23;

    private static bool IsExpiredSlot(string date, int hour)
    {
        var now = DateTimeOffset.Now;
        if (!DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var slotDate))
            return false;

        var today = DateOnly.FromDateTime(now.DateTime);
        return slotDate < today || (slotDate == today && hour <= now.Hour);
    }
}

