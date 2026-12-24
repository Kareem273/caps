using System.Data;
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
public sealed class AdminController(
    YallaMatchDbContext db,
    IWebHostEnvironment env,
    IVenueAuthorizationService venueAuth,
    ICourtSlotLockService slotLocks,
    INotificationService notifications) : ControllerBase
{
    [HttpGet("refunds")]
    public async Task<ActionResult<List<RefundDto>>> GetRefunds()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.ViewFinancials);
        if (accessible is not null && accessible.Count == 0 && !venueAuth.IsSuperAdmin())
        {
            return Forbid();
        }

        var query = db.RefundRecords.AsNoTracking();

        if (accessible is not null)
        {
            query = query.Where(r => accessible.Contains(r.Reservation.CourtId));
        }

        var refunds = await query
            .OrderByDescending(r => r.RefundedAtUtc)
            .Select(r => new RefundDto(
                r.Id,
                r.ReservationId,
                r.Reservation.Court != null ? r.Reservation.Court.Name : null,
                r.Reservation.CustomerName,
                r.Reservation.CustomerPhone,
                r.Reservation.Date,
                r.Reservation.FromHour,
                r.Reservation.ToHour,
                r.Amount,
                r.Reason,
                r.RefundedAtUtc))
            .ToListAsync();

        return Ok(refunds);
    }

    [HttpGet("reservations/{id:guid}/payment-screenshot")]
    public async Task<IActionResult> GetPaymentScreenshot(Guid id)
    {
        var info = await db.PaymentConfirmations
            .AsNoTracking()
            .Where(c => c.ReservationId == id)
            .Select(c => new { c.ScreenshotPath, c.Reservation.CourtId })
            .FirstOrDefaultAsync();

        if (info is null || string.IsNullOrWhiteSpace(info.ScreenshotPath)) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(info.CourtId, VenuePermission.VerifyPayments)) return Forbid();

        var storedPath = info.ScreenshotPath;
        if (storedPath.StartsWith("data:", StringComparison.OrdinalIgnoreCase))
        {
            var commaIndex = storedPath.IndexOf(',');
            if (commaIndex > 0)
            {
                var header = storedPath[..commaIndex];
                var base64 = storedPath[(commaIndex + 1)..];
                var mimeType = "image/jpeg";
                var semiIndex = header.IndexOf(';');
                if (semiIndex > 5)
                {
                    mimeType = header[5..semiIndex];
                }
                return File(Convert.FromBase64String(base64), mimeType);
            }
        }

        var fileName = Path.GetFileName(storedPath);
        var protectedPath = Path.Combine(env.ContentRootPath, "App_Data", "payment-screenshots", fileName);
        if (System.IO.File.Exists(protectedPath))
        {
            return PhysicalFile(protectedPath, ImageContentType(fileName));
        }

        var legacyRoot = env.WebRootPath ?? Path.Combine(env.ContentRootPath, "wwwroot");
        var legacyPath = Path.Combine(legacyRoot, "payment-screenshots", fileName);
        if (System.IO.File.Exists(legacyPath)) return PhysicalFile(legacyPath, ImageContentType(fileName));

        return NotFound();
    }

    [HttpPost("reservations/{id:guid}/approve-payment")]
    public async Task<IActionResult> ApprovePayment(Guid id)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);
        try
        {
            var reservation = await db.Reservations
                .Include(r => r.Court)
                .Include(r => r.PaymentConfirmation)
                .FirstOrDefaultAsync(r => r.Id == id);

            if (reservation is null) return NotFound();
            if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.VerifyPayments))
                return Forbid();

            var existingConfirmed = await db.Reservations
                .AnyAsync(r => r.Id != id
                            && r.CourtId == reservation.CourtId
                            && r.Date == reservation.Date
                            && (r.Status == ReservationStatus.Confirmed || r.Status == ReservationStatus.CheckedIn)
                            && reservation.FromHour <= r.ToHour
                            && reservation.ToHour >= r.FromHour);

            if (existingConfirmed)
            {
                return Conflict("هذا الموعد تم تأكيده بالفعل لحجز آخر.");
            }

            reservation.PaymentStatus = PaymentStatus.Approved;
            reservation.Status = ReservationStatus.Confirmed;
            reservation.HoldExpiresAtUtc = null;

            if (reservation.PaymentConfirmation is not null)
            {
                reservation.PaymentConfirmation.Status = PaymentStatus.Approved;
                reservation.PaymentConfirmation.ReviewedAtUtc = DateTimeOffset.UtcNow;
            }

            reservation.QrToken ??= Codes.NewQrToken(reservation.Id);
            reservation.TrackingCode ??= Codes.NewTrackingCode();

            var hasLockUnits = await db.CourtSlotUnits.AnyAsync(u => u.OwnerId == reservation.Id);
            if (hasLockUnits)
            {
                await slotLocks.UpdateHoldExpiryAsync(
                    reservation.Id,
                    reservation.CourtId,
                    reservation.Date,
                    reservation.FromHour,
                    reservation.ToHour,
                    allocationType: "ConfirmedBooking",
                    newHoldExpiresAtUtc: null,
                    broadcastStatus: "Booked",
                    reason: "Payment confirmed");
            }
            else
            {
                await slotLocks.AcquireSlotsAsync(
                    reservation.CourtId,
                    reservation.Date,
                    reservation.FromHour,
                    reservation.ToHour,
                    allocationType: "ConfirmedBooking",
                    ownerId: reservation.Id,
                    holdExpiresAtUtc: null,
                    broadcastStatus: "Booked",
                    reason: "Payment confirmed");
            }

            var conflictingPending = await db.Reservations
                .Include(r => r.PaymentConfirmation)
                .Where(r => r.Id != id
                         && r.CourtId == reservation.CourtId
                         && r.Date == reservation.Date
                         && (r.Status == ReservationStatus.PendingPaymentVerification
                          || r.Status == ReservationStatus.AwaitingPaymentScreenshot)
                         && reservation.FromHour <= r.ToHour
                         && reservation.ToHour >= r.FromHour)
                .ToListAsync();

            foreach (var conflict in conflictingPending)
            {
                conflict.Status = ReservationStatus.Rejected;
                conflict.PaymentStatus = PaymentStatus.Rejected;
                conflict.HoldExpiresAtUtc = null;
                conflict.RejectionReason = "تم تأكيد الحجز لمستخدم آخر على نفس الموعد.";
                if (conflict.PaymentConfirmation is not null)
                {
                    conflict.PaymentConfirmation.Status = PaymentStatus.Rejected;
                    conflict.PaymentConfirmation.RejectionReason = conflict.RejectionReason;
                    conflict.PaymentConfirmation.ReviewedAtUtc = DateTimeOffset.UtcNow;
                }
            }

            db.AuditLogs.Add(new AuditLog
            {
                VenueId = reservation.VenueId ?? reservation.Court?.VenueId,
                AdminEmail = venueAuth.GetCallerEmail(),
                AdminRole = venueAuth.GetCallerRoleLabel(),
                Action = "قبول الدفع وتأكيد الحجز",
                Details = $"تم قبول إيصال الدفع للحجز #{reservation.TrackingCode} ({reservation.CustomerName}) على ملعب {reservation.Court?.Name}. تم إلغاء {conflictingPending.Count} حجوزات متعارضة تلقائياً.",
                Category = "Payment",
                Timestamp = DateTimeOffset.UtcNow
            });

            db.AppNotifications.Add(new AppNotification
            {
                RecipientUserId = reservation.CustomerId,
                RecipientSessionId = reservation.CustomerSessionId,
                Type = "BOOKING_CONFIRMED",
                Title = "Booking Confirmed!",
                Body = $"Your payment was approved for {reservation.Court?.Name ?? "the court"} on {reservation.Date} ({reservation.FromHour}:00–{reservation.ToHour + 1}:00). Code: #{reservation.TrackingCode}",
                ReferenceId = reservation.Id.ToString(),
                CreatedAtUtc = DateTimeOffset.UtcNow
            });

            foreach (var conflict in conflictingPending)
            {
                db.AppNotifications.Add(new AppNotification
                {
                    RecipientUserId = conflict.CustomerId,
                    RecipientSessionId = conflict.CustomerSessionId,
                    Type = "BOOKING_REJECTED",
                    Title = "Booking Cancelled",
                    Body = $"Another booking was confirmed for {reservation.Court?.Name ?? "the court"} on {conflict.Date} ({conflict.FromHour}:00–{conflict.ToHour + 1}:00).",
                    ReferenceId = conflict.Id.ToString(),
                    CreatedAtUtc = DateTimeOffset.UtcNow
                });
            }

            await db.SaveChangesAsync();
            await transaction.CommitAsync();

            if (!string.IsNullOrWhiteSpace(reservation.CustomerPhone))
            {
                _ = notifications.SendBookingConfirmationAsync(
                    reservation.CustomerPhone,
                    reservation.Court?.Name ?? "Court",
                    reservation.Date,
                    reservation.FromHour,
                    reservation.ToHour,
                    reservation.QrToken);
            }

            return Ok(reservation.ToDto());
        }
        catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
        {
            await transaction.RollbackAsync();
            return Conflict("هذا الموعد تم تأكيده أو حجزه بالفعل.");
        }
    }

    [HttpPost("reservations/{id:guid}/reject-payment")]
    public async Task<IActionResult> RejectPayment(Guid id, RejectPaymentRequest request)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);

        var reservation = await db.Reservations
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .FirstOrDefaultAsync(r => r.Id == id);

        if (reservation is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        reservation.PaymentStatus = PaymentStatus.Rejected;
        reservation.Status = ReservationStatus.Rejected;
        reservation.HoldExpiresAtUtc = null;
        reservation.RejectionReason = request.Reason;
        if (reservation.PaymentConfirmation is not null)
        {
            reservation.PaymentConfirmation.Status = PaymentStatus.Rejected;
            reservation.PaymentConfirmation.ReviewedAtUtc = DateTimeOffset.UtcNow;
            reservation.PaymentConfirmation.RejectionReason = request.Reason;
        }

        await slotLocks.ReleaseSlotsAsync(
            reservation.Id,
            reservation.CourtId,
            reservation.Date,
            reservation.FromHour,
            reservation.ToHour,
            "Payment rejected");

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = reservation.VenueId ?? reservation.Court?.VenueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "رفض إيصال الدفع",
            Details = $"تم رفض إيصال الدفع للحجز #{reservation.TrackingCode} ({reservation.CustomerName}) على ملعب {reservation.Court?.Name}. السبب: {request.Reason}",
            Category = "Payment",
            Timestamp = DateTimeOffset.UtcNow
        });

        db.AppNotifications.Add(new AppNotification
        {
            RecipientUserId = reservation.CustomerId,
            RecipientSessionId = reservation.CustomerSessionId,
            Type = "PAYMENT_REJECTED",
            Title = "Payment Rejected",
            Body = $"Your payment for {reservation.Court?.Name ?? "the court"} on {reservation.Date} ({reservation.FromHour}:00–{reservation.ToHour + 1}:00) was rejected. Reason: {request.Reason}",
            ReferenceId = reservation.Id.ToString(),
            CreatedAtUtc = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        await transaction.CommitAsync();
        return NoContent();
    }

    [HttpPost("reservations/{id:guid}/cancel")]
    public async Task<IActionResult> CancelReservation(Guid id, CancelReservationRequest request)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);

        var reservation = await db.Reservations
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .FirstOrDefaultAsync(r => r.Id == id);

        if (reservation is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.ManageSlots))
            return Forbid();
        if (reservation.Status == ReservationStatus.CheckedIn) return Conflict("A checked-in reservation cannot be cancelled.");
        if (reservation.Status == ReservationStatus.Cancelled) return Conflict("Reservation is already cancelled.");

        reservation.Status = ReservationStatus.Cancelled;
        reservation.HoldExpiresAtUtc = null;
        reservation.RejectionReason = string.IsNullOrWhiteSpace(request.Reason) ? "Cancelled by admin because payment was not received." : request.Reason.Trim();
        if (reservation.PaymentStatus != PaymentStatus.Approved)
        {
            reservation.PaymentStatus = PaymentStatus.Rejected;
            if (reservation.PaymentConfirmation is not null)
            {
                reservation.PaymentConfirmation.Status = PaymentStatus.Rejected;
                reservation.PaymentConfirmation.RejectionReason = reservation.RejectionReason;
                reservation.PaymentConfirmation.ReviewedAtUtc = DateTimeOffset.UtcNow;
            }
        }

        await slotLocks.ReleaseSlotsAsync(
            reservation.Id,
            reservation.CourtId,
            reservation.Date,
            reservation.FromHour,
            reservation.ToHour,
            "Cancelled by admin");

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = reservation.VenueId ?? reservation.Court?.VenueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "إلغاء حجز",
            Details = $"قام المشرف بإلغاء الحجز #{reservation.TrackingCode} ({reservation.CustomerName}) على ملعب {reservation.Court?.Name}. السبب: {reservation.RejectionReason}",
            Category = "Reservation",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        await transaction.CommitAsync();

        if (!string.IsNullOrWhiteSpace(reservation.CustomerPhone))
        {
            _ = notifications.SendSlotCancelledAsync(
                reservation.CustomerPhone,
                reservation.Court?.Name ?? "Court",
                reservation.Date,
                reservation.RejectionReason);
        }

        return Ok(reservation.ToDto());
    }

    [HttpGet("refund-requests")]
    public async Task<ActionResult<List<ReservationDto>>> GetRefundRequests()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.ProcessRefunds);
        if (accessible is not null && accessible.Count == 0 && !venueAuth.IsSuperAdmin())
        {
            return Forbid();
        }

        var query = db.Reservations
            .AsNoTracking()
            .Include(r => r.Court)
            .Where(r => r.PaymentStatus == PaymentStatus.RefundRequested);

        if (accessible is not null)
        {
            query = query.Where(r => accessible.Contains(r.CourtId));
        }

        var requests = await query.OrderByDescending(r => r.CreatedAtUtc).ToListAsync();
        return Ok(requests.Select(r => r.ToDto()));
    }

    [HttpPost("reservations/{id:guid}/refund")]
    public async Task<ActionResult<RefundDto>> MarkRefunded(Guid id, ProcessRefundRequest request)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);

        var reservation = await db.Reservations
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .Include(r => r.Refund)
            .FirstOrDefaultAsync(r => r.Id == id);

        if (reservation is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.ProcessRefunds))
            return Forbid();
        if (reservation.Refund is not null) return Conflict("This reservation has already been refunded.");
        if (reservation.PaymentStatus != PaymentStatus.Approved && reservation.PaymentStatus != PaymentStatus.RefundRequested)
            return Conflict("Only confirmed, paid, or refund-requested reservations can be refunded.");

        var refund = new RefundRecord
        {
            ReservationId = reservation.Id,
            Amount = reservation.Price,
            Reason = string.IsNullOrWhiteSpace(request?.Reason) ? reservation.RejectionReason ?? "Refunded by admin." : request.Reason.Trim(),
        };

        reservation.Status = ReservationStatus.Cancelled;
        reservation.PaymentStatus = PaymentStatus.Refunded;
        reservation.HoldExpiresAtUtc = null;
        reservation.RejectionReason = refund.Reason;
        if (reservation.PaymentConfirmation is not null)
        {
            reservation.PaymentConfirmation.Status = PaymentStatus.Refunded;
            reservation.PaymentConfirmation.ReviewedAtUtc = refund.RefundedAtUtc;
            reservation.PaymentConfirmation.RejectionReason = reservation.RejectionReason;
        }

        db.RefundRecords.Add(refund);

        await slotLocks.ReleaseSlotsAsync(
            reservation.Id,
            reservation.CourtId,
            reservation.Date,
            reservation.FromHour,
            reservation.ToHour,
            "Refunded");

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = reservation.VenueId ?? reservation.Court?.VenueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "اعتماد استرداد مالي (Refund)",
            Details = $"تمت الموافقة على استرداد مبلغ {refund.Amount} ج.م للحجز #{reservation.TrackingCode} ({reservation.CustomerName}). السبب: {refund.Reason}",
            Category = "Payment",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        await transaction.CommitAsync();
        return Ok(refund.ToDto());
    }

    [HttpPost("reservations/{id:guid}/refund/approve")]
    public Task<ActionResult<RefundDto>> ApproveRefund(Guid id, ProcessRefundRequest request) =>
        MarkRefunded(id, request);

    [HttpPost("reservations/{id:guid}/refund/reject")]
    public async Task<IActionResult> RejectRefund(Guid id, ProcessRefundRequest request)
    {
        var reservation = await db.Reservations
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .FirstOrDefaultAsync(r => r.Id == id);

        if (reservation is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.ProcessRefunds))
            return Forbid();
        if (reservation.PaymentStatus != PaymentStatus.RefundRequested)
            return Conflict("Reservation is not pending refund review.");

        reservation.PaymentStatus = PaymentStatus.Approved;
        reservation.RejectionReason = string.IsNullOrWhiteSpace(request?.Reason) ? "Refund request rejected by admin." : request.Reason.Trim();
        if (reservation.PaymentConfirmation is not null)
        {
            reservation.PaymentConfirmation.Status = PaymentStatus.Approved;
            reservation.PaymentConfirmation.RejectionReason = reservation.RejectionReason;
        }

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = reservation.VenueId ?? reservation.Court?.VenueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "رفض طلب استرداد مالي",
            Details = $"تم رفض طلب استرداد الحجز #{reservation.TrackingCode} ({reservation.CustomerName}). السبب: {reservation.RejectionReason}",
            Category = "Payment",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        return Ok(reservation.ToDto());
    }

    [HttpPost("qr/validate")]
    public async Task<IActionResult> ValidateQr(QrRequest request)
    {
        var reservation = await db.Reservations
            .Include(r => r.Court)
            .FirstOrDefaultAsync(r => r.QrToken == request.QrToken);

        if (reservation is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.CheckInPlayers))
            return Forbid();

        return Ok(reservation.ToDto());
    }

    [HttpPost("qr/check-in")]
    public async Task<IActionResult> CheckIn(QrRequest request)
    {
        var reservation = await db.Reservations
            .Include(r => r.Court)
            .FirstOrDefaultAsync(r => r.QrToken == request.QrToken);

        if (reservation is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(reservation.CourtId, VenuePermission.CheckInPlayers))
            return Forbid();
        if (reservation.Status != ReservationStatus.Confirmed) return Conflict("Reservation is not confirmed.");

        reservation.Status = ReservationStatus.CheckedIn;
        reservation.CheckedInAtUtc = DateTimeOffset.UtcNow;

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = reservation.VenueId ?? reservation.Court?.VenueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "تسجيل حضور اللاعب (Check-In)",
            Details = $"تم تأكيد وتسجيل حضور اللاعب {reservation.CustomerName} للحجز #{reservation.TrackingCode} على ملعب {reservation.Court?.Name}.",
            Category = "Check-In",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        return Ok(reservation.ToDto());
    }

    [HttpGet("audit-logs")]
    public async Task<ActionResult<List<AuditLogDto>>> GetAuditLogs()
    {
        var adminId = venueAuth.GetCallerAdminId();
        var isSuperAdmin = venueAuth.IsSuperAdmin();

        var query = db.AuditLogs.AsNoTracking().AsQueryable();
        if (!isSuperAdmin && adminId is Guid callerId)
        {
            var role = Enum.TryParse<UserRole>(venueAuth.GetCallerRoleLabel(), true, out var parsed)
                ? parsed
                : UserRole.Admin;
            var (venues, _) = await venueAuth.GetCallerVenuesAsync(callerId, role);
            var venueIds = venues.Select(v => v.VenueId).ToList();
            query = query.Where(a => a.VenueId != null && venueIds.Contains(a.VenueId.Value));
        }

        var logs = await query
            .OrderByDescending(a => a.Timestamp)
            .Take(200)
            .ToListAsync();

        return Ok(logs.Select(l => l.ToDto()));
    }

    [HttpGet("tournament-teams")]
    public async Task<IActionResult> GetTournamentTeams()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.VerifyPayments);
        var query = db.TournamentTeams
            .AsNoTracking()
            .Include(t => t.Tournament)
            .Where(t => t.Status != TournamentTeamStatus.Withdrawn)
            .AsQueryable();

        if (accessible is not null)
        {
            query = query.Where(t => accessible.Contains(t.Tournament.CourtId));
        }

        var teams = await query
            .OrderByDescending(t => t.JoinedAtUtc)
            .ToListAsync();

        return Ok(teams.Select(t => t.ToDto(includeScreenshotUrl: true)));
    }

    [HttpGet("tournament-teams/{teamId:guid}/payment-screenshot")]
    public async Task<IActionResult> GetTournamentTeamScreenshot(Guid teamId)
    {
        var info = await db.TournamentTeams
            .AsNoTracking()
            .Where(t => t.Id == teamId)
            .Select(t => new { t.ScreenshotPath, t.Tournament.CourtId })
            .FirstOrDefaultAsync();

        if (info is null || string.IsNullOrWhiteSpace(info.ScreenshotPath)) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(info.CourtId, VenuePermission.VerifyPayments)) return Forbid();

        if (info.ScreenshotPath.StartsWith("data:", StringComparison.OrdinalIgnoreCase))
        {
            var commaIndex = info.ScreenshotPath.IndexOf(',');
            if (commaIndex > 0)
            {
                var header = info.ScreenshotPath[..commaIndex];
                var base64 = info.ScreenshotPath[(commaIndex + 1)..];
                var mimeType = "image/jpeg";
                var semiIndex = header.IndexOf(';');
                if (semiIndex > 5) mimeType = header[5..semiIndex];
                return File(Convert.FromBase64String(base64), mimeType);
            }
        }

        return NotFound();
    }

    [HttpPost("tournament-teams/{teamId:guid}/approve-payment")]
    public async Task<IActionResult> ApproveTournamentTeamPayment(Guid teamId)
    {
        var team = await db.TournamentTeams
            .Include(t => t.Tournament)
            .FirstOrDefaultAsync(t => t.Id == teamId);
        if (team is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(team.Tournament.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        team.PaymentStatus = PaymentStatus.Approved;
        team.Status = TournamentTeamStatus.Approved;
        team.ReviewedAtUtc = DateTimeOffset.UtcNow;
        team.QrToken ??= Codes.NewQrToken(team.Id);
        team.TrackingCode ??= Codes.NewTrackingCode();

        await db.SaveChangesAsync();
        return Ok(team.ToDto(includeScreenshotUrl: true));
    }

    [HttpPost("tournament-teams/{teamId:guid}/reject-payment")]
    public async Task<IActionResult> RejectTournamentTeamPayment(Guid teamId, RejectPaymentRequest request)
    {
        var team = await db.TournamentTeams
            .Include(t => t.Tournament)
            .FirstOrDefaultAsync(t => t.Id == teamId);
        if (team is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(team.Tournament.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        team.PaymentStatus = PaymentStatus.Rejected;
        team.Status = TournamentTeamStatus.Rejected;
        team.RejectionReason = request.Reason;
        team.ReviewedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync();
        return Ok(team.ToDto(includeScreenshotUrl: true));
    }

    [HttpGet("tournaments")]
    public async Task<IActionResult> GetAdminTournaments()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.VerifyPayments);
        var query = db.FriendlyTournaments
            .AsNoTracking()
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .Where(t => t.Status != FriendlyTournamentStatus.Cancelled)
            .AsQueryable();

        if (accessible is not null)
        {
            query = query.Where(t => accessible.Contains(t.CourtId));
        }

        var list = await query
            .OrderByDescending(t => t.CreatedAtUtc)
            .ToListAsync();

        return Ok(list.Select(t => t.ToDto(includeActivationScreenshotUrl: true)));
    }

    [HttpGet("tournaments/{id:guid}/activation-screenshot")]
    public async Task<IActionResult> GetTournamentActivationScreenshot(Guid id)
    {
        var info = await db.FriendlyTournaments
            .AsNoTracking()
            .Where(t => t.Id == id)
            .Select(t => new { t.ActivationScreenshotPath, t.CourtId })
            .FirstOrDefaultAsync();

        if (info is null || string.IsNullOrWhiteSpace(info.ActivationScreenshotPath)) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(info.CourtId, VenuePermission.VerifyPayments)) return Forbid();

        if (info.ActivationScreenshotPath.StartsWith("data:", StringComparison.OrdinalIgnoreCase))
        {
            var commaIndex = info.ActivationScreenshotPath.IndexOf(',');
            if (commaIndex > 0)
            {
                var header = info.ActivationScreenshotPath[..commaIndex];
                var base64 = info.ActivationScreenshotPath[(commaIndex + 1)..];
                var mimeType = "image/jpeg";
                var semiIndex = header.IndexOf(';');
                if (semiIndex > 5) mimeType = header[5..semiIndex];
                return File(Convert.FromBase64String(base64), mimeType);
            }
        }

        return NotFound();
    }

    [HttpPost("tournaments/{id:guid}/approve-activation")]
    public async Task<IActionResult> ApproveTournamentActivation(Guid id)
    {
        var tournament = await db.FriendlyTournaments
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);
        if (tournament is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(tournament.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        tournament.ActivationPaymentStatus = PaymentStatus.Approved;
        tournament.ActivationRejectionReason = null;
        tournament.ActivationReviewedAtUtc = DateTimeOffset.UtcNow;
        if (tournament.Status == FriendlyTournamentStatus.PendingActivation)
        {
            tournament.Status = FriendlyTournamentStatus.Open;
        }

        await db.SaveChangesAsync();
        return Ok(tournament.ToDto(includeActivationScreenshotUrl: true));
    }

    [HttpPost("tournaments/{id:guid}/reject-activation")]
    public async Task<IActionResult> RejectTournamentActivation(Guid id, RejectPaymentRequest request)
    {
        var tournament = await db.FriendlyTournaments
            .Include(t => t.Court)
            .Include(t => t.Teams)
            .Include(t => t.Matches)
            .FirstOrDefaultAsync(t => t.Id == id);
        if (tournament is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(tournament.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        tournament.ActivationPaymentStatus = PaymentStatus.Rejected;
        tournament.ActivationRejectionReason = request.Reason;
        tournament.ActivationReviewedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync();
        return Ok(tournament.ToDto(includeActivationScreenshotUrl: true));
    }

    [HttpGet("open-match-players")]
    public async Task<IActionResult> GetOpenMatchPlayers()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.VerifyPayments);
        var query = db.OpenMatchPlayers
            .AsNoTracking()
            .Include(p => p.OpenMatch)
            .Where(p => !p.IsWithdrawn)
            .AsQueryable();

        if (accessible is not null)
        {
            query = query.Where(p => accessible.Contains(p.OpenMatch.CourtId));
        }

        var players = await query
            .OrderByDescending(p => p.JoinedAtUtc)
            .ToListAsync();

        return Ok(players.Select(p => p.ToDto(includeScreenshotUrl: true)));
    }

    [HttpGet("open-match-players/{playerId:guid}/payment-screenshot")]
    public async Task<IActionResult> GetOpenMatchPlayerScreenshot(Guid playerId)
    {
        var info = await db.OpenMatchPlayers
            .AsNoTracking()
            .Where(p => p.Id == playerId)
            .Select(p => new { p.ScreenshotPath, p.OpenMatch.CourtId })
            .FirstOrDefaultAsync();

        if (info is null || string.IsNullOrWhiteSpace(info.ScreenshotPath)) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(info.CourtId, VenuePermission.VerifyPayments)) return Forbid();

        if (info.ScreenshotPath.StartsWith("data:", StringComparison.OrdinalIgnoreCase))
        {
            var commaIndex = info.ScreenshotPath.IndexOf(',');
            if (commaIndex > 0)
            {
                var header = info.ScreenshotPath[..commaIndex];
                var base64 = info.ScreenshotPath[(commaIndex + 1)..];
                var mimeType = "image/jpeg";
                var semiIndex = header.IndexOf(';');
                if (semiIndex > 5) mimeType = header[5..semiIndex];
                return File(Convert.FromBase64String(base64), mimeType);
            }
        }

        return NotFound();
    }

    [HttpPost("open-match-players/{playerId:guid}/approve-payment")]
    public async Task<IActionResult> ApproveOpenMatchPlayerPayment(Guid playerId)
    {
        var player = await db.OpenMatchPlayers
            .Include(p => p.OpenMatch)
                .ThenInclude(m => m.Players)
            .FirstOrDefaultAsync(p => p.Id == playerId);
        if (player is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(player.OpenMatch.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        player.PaymentStatus = PaymentStatus.Approved;
        player.RejectionReason = null;
        player.ReviewedAtUtc = DateTimeOffset.UtcNow;
        player.QrToken ??= Codes.NewQrToken(player.Id);
        player.TrackingCode ??= Codes.NewTrackingCode();

        var activePlayers = player.OpenMatch.Players.Where(p => !p.IsWithdrawn).ToList();
        if (activePlayers.Count >= player.OpenMatch.MaxPlayers &&
            activePlayers.All(p => p.PaymentStatus == PaymentStatus.Approved))
        {
            player.OpenMatch.Status = OpenMatchStatus.Confirmed;
        }

        await db.SaveChangesAsync();
        return Ok(player.ToDto(includeScreenshotUrl: true));
    }

    [HttpPost("open-match-players/{playerId:guid}/reject-payment")]
    public async Task<IActionResult> RejectOpenMatchPlayerPayment(Guid playerId, RejectPaymentRequest request)
    {
        var player = await db.OpenMatchPlayers
            .Include(p => p.OpenMatch)
            .FirstOrDefaultAsync(p => p.Id == playerId);
        if (player is null) return NotFound();
        if (!await venueAuth.HasCourtPermissionAsync(player.OpenMatch.CourtId, VenuePermission.VerifyPayments))
            return Forbid();

        player.PaymentStatus = PaymentStatus.Rejected;
        player.RejectionReason = request.Reason;
        player.ReviewedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync();
        return Ok(player.ToDto(includeScreenshotUrl: true));
    }

    private static string ImageContentType(string fileName) =>
        Path.GetExtension(fileName).ToLowerInvariant() switch
        {
            ".png" => "image/png",
            ".webp" => "image/webp",
            _ => "image/jpeg"
        };
}

