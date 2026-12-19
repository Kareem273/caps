using System.Data;
using System.Globalization;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using QRCoder;
using YallaMatch.Api.Requests;
using YallaMatch.Contracts;
using YallaMatch.Infrastructure.Persistence;

using YallaMatch.Infrastructure.Security;


namespace YallaMatch.Api.Controllers;

[ApiController]
[Route("api/reservations")]
public sealed class ReservationsController(
    YallaMatchDbContext db,
    IWebHostEnvironment env,
    ICourtSlotLockService slotLocks,
    IVenueAuthorizationService venueAuth,
    INotificationService notifications) : ControllerBase
{
    public static readonly TimeSpan HoldTtl = TimeSpan.FromMinutes(10);
    public static readonly TimeSpan PendingReviewExtension = TimeSpan.FromHours(4);

    [HttpGet]
    [Authorize(Roles = "SuperAdmin,Admin,CourtOwner")]
    public async Task<IActionResult> GetReservations()
    {
        var accessibleCourtIds = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.ViewDashboard);

        var query = db.Reservations
            .AsNoTracking()
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .AsQueryable();

        if (accessibleCourtIds is not null)
        {
            query = query.Where(r => accessibleCourtIds.Contains(r.CourtId));
        }

        var reservations = await query
            .OrderByDescending(r => r.CreatedAtUtc)
            .ToListAsync();

        return Ok(reservations.Select(r => r.ToDto()));
    }

    [HttpGet("mine")]
    [EnableRateLimiting("customer-read")]
    public async Task<IActionResult> GetMyReservations()
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        var reservations = await db.Reservations
            .AsNoTracking()
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .Where(r =>
                (customerId != null && r.CustomerId == customerId) ||
                (!string.IsNullOrEmpty(sessionHash) && r.CustomerSessionId == sessionHash))
            .OrderByDescending(r => r.CreatedAtUtc)
            .ToListAsync();

        return Ok(reservations.Select(r => r.ToCustomerDto()));
    }

    [HttpPost]
    [EnableRateLimiting("booking")]
    public async Task<IActionResult> CreateReservation(CreateReservationRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();
        if (!IsValidSlot(request.Date, request.FromHour, request.ToHour))
            return BadRequest("Use a valid date and hours from 0 to 23.");

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);
        try
        {
            var court = await db.Courts.FirstOrDefaultAsync(c => c.Id == request.CourtId && c.IsActive);
            if (court is null) return NotFound("Court not found.");

            if (IsExpiredSlot(request.Date, request.FromHour))
                return Conflict("Selected time has already started.");

            Customer? customer = customerId is Guid cId
                ? await db.Customers.FirstOrDefaultAsync(c => c.Id == cId)
                : null;

            var resolvedName = !string.IsNullOrWhiteSpace(request.CustomerName)
                ? request.CustomerName.Trim()
                : customer?.Name;
            var resolvedPhone = !string.IsNullOrWhiteSpace(request.CustomerPhone)
                ? request.CustomerPhone.Trim()
                : customer?.Phone;

            var nowUtc = DateTimeOffset.UtcNow;
            var holdExpiresAt = nowUtc.Add(HoldTtl);

            var reservation = new Reservation
            {
                VenueId = court.VenueId,
                CourtId = request.CourtId,
                CustomerId = customer?.Id,
                CustomerSessionId = sessionHash,
                CustomerName = resolvedName,
                CustomerPhone = resolvedPhone,
                Date = request.Date,
                FromHour = request.FromHour,
                ToHour = request.ToHour,
                Price = court.Price * (request.ToHour - request.FromHour + 1),
                Source = BookingSource.Online,
                IsRecorded = court.SportType == CourtSportType.Football && request.IsRecorded,
                Status = ReservationStatus.AwaitingPaymentScreenshot,
                PaymentStatus = PaymentStatus.NotUploaded,
                CreatedAtUtc = nowUtc,
                HoldExpiresAtUtc = holdExpiresAt
            };

            reservation.QrToken ??= Codes.NewQrToken(reservation.Id);
            reservation.TrackingCode ??= Codes.NewTrackingCode();

            await slotLocks.AcquireSlotsAsync(
                court.Id,
                request.Date,
                request.FromHour,
                request.ToHour,
                allocationType: "OnlineHold",
                ownerId: reservation.Id,
                holdExpiresAtUtc: holdExpiresAt,
                broadcastStatus: "Held",
                reason: "10-Minute Hold");

            db.Reservations.Add(reservation);
            await db.SaveChangesAsync();
            await transaction.CommitAsync();

            if (!string.IsNullOrWhiteSpace(request.CustomerPhone))
            {
                _ = notifications.SendPaymentReminderAsync(request.CustomerPhone, reservation.TrackingCode, 10);
            }

            reservation.Court = court;
            return Created($"/api/reservations/{reservation.Id}", reservation.ToCustomerDto());
        }
        catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
        {
            await transaction.RollbackAsync();
            return Conflict("Selected time is unavailable.");
        }
    }

    [HttpPost("{id:guid}/payment-confirmation")]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(ImageUploads.MaxImageSizeBytes)]
    [EnableRateLimiting("uploads")]
    public async Task<IActionResult> UploadPaymentConfirmation(Guid id, [FromForm(Name = "screenshot")] IFormFile? screenshot)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();
        if (!ImageUploads.TryValidate(screenshot, out var contentType, out _, out var validationError))
            return BadRequest(validationError);

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);

        var reservation = await db.Reservations
            .Include(r => r.Court)
            .Include(r => r.PaymentConfirmation)
            .FirstOrDefaultAsync(r => r.Id == id);
        if (reservation is null) return NotFound();
        if (!CanCustomerAccess(reservation, sessionHash, customerId)) return Forbid();

        var nowUtc = DateTimeOffset.UtcNow;
        if (reservation.Status == ReservationStatus.Cancelled || reservation.Status == ReservationStatus.Rejected)
        {
            return Conflict("This reservation is no longer active.");
        }

        if (reservation.Status == ReservationStatus.AwaitingPaymentScreenshot &&
            reservation.HoldExpiresAtUtc is not null &&
            reservation.HoldExpiresAtUtc <= nowUtc)
        {
            return Conflict("Your 10-minute payment hold has expired. Please select a slot again.");
        }

        byte[] imageBytes;
        await using (var memoryStream = new MemoryStream())
        {
            await screenshot!.CopyToAsync(memoryStream);
            imageBytes = memoryStream.ToArray();
        }

        var base64DataUri = $"data:{contentType};base64,{Convert.ToBase64String(imageBytes)}";
        var confirmation = reservation.PaymentConfirmation;
        if (confirmation is null)
        {
            confirmation = new PaymentConfirmation
            {
                ReservationId = reservation.Id,
                ScreenshotPath = base64DataUri,
                Status = PaymentStatus.PendingVerification
            };
            db.PaymentConfirmations.Add(confirmation);
        }
        else
        {
            DeletePrivatePaymentFile(confirmation.ScreenshotPath);
            confirmation.ScreenshotPath = base64DataUri;
            confirmation.Status = PaymentStatus.PendingVerification;
            confirmation.ReviewedAtUtc = null;
            confirmation.RejectionReason = null;
            confirmation.UploadedAtUtc = nowUtc;
        }

        // Extend hold TTL while payment screenshot awaits admin verification.
        var reviewDeadline = nowUtc.Add(PendingReviewExtension);
        reservation.PaymentStatus = PaymentStatus.PendingVerification;
        reservation.Status = ReservationStatus.PendingPaymentVerification;
        reservation.HoldExpiresAtUtc = reviewDeadline;
        reservation.PaymentConfirmation = confirmation;

        await slotLocks.UpdateHoldExpiryAsync(
            reservation.Id,
            reservation.CourtId,
            reservation.Date,
            reservation.FromHour,
            reservation.ToHour,
            allocationType: "PendingReview",
            newHoldExpiresAtUtc: reviewDeadline,
            broadcastStatus: "Booked",
            reason: "Pending payment review");

        await db.SaveChangesAsync();
        await transaction.CommitAsync();
        return Ok(reservation.ToCustomerDto());
    }

    [HttpPost("{id:guid}/customer")]
    public async Task<IActionResult> UpdateReservationCustomer(Guid id, [FromBody] UpdateReservationCustomerRequest request)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted);

        var reservation = await db.Reservations
            .Include(r => r.Court)
            .FirstOrDefaultAsync(r => r.Id == id);
        if (reservation is null) return NotFound();
        if (!CanCustomerAccess(reservation, sessionHash, customerId)) return Forbid();

        var nowUtc = DateTimeOffset.UtcNow;
        if (reservation.Status == ReservationStatus.Cancelled || reservation.Status == ReservationStatus.Rejected)
            return Conflict("Selected time is no longer available.");

        if (reservation.Status == ReservationStatus.AwaitingPaymentScreenshot &&
            reservation.HoldExpiresAtUtc is not null &&
            reservation.HoldExpiresAtUtc <= nowUtc)
            return Conflict("Your 10-minute payment hold has expired. Please select a slot again.");

        reservation.CustomerName = string.IsNullOrWhiteSpace(request.CustomerName) ? null : request.CustomerName.Trim();
        reservation.CustomerPhone = string.IsNullOrWhiteSpace(request.CustomerPhone) ? null : request.CustomerPhone.Trim();
        reservation.Status = ReservationStatus.PendingPaymentVerification;
        reservation.HoldExpiresAtUtc = nowUtc.Add(PendingReviewExtension);

        await slotLocks.UpdateHoldExpiryAsync(
            reservation.Id,
            reservation.CourtId,
            reservation.Date,
            reservation.FromHour,
            reservation.ToHour,
            allocationType: "PendingReview",
            newHoldExpiresAtUtc: reservation.HoldExpiresAtUtc,
            broadcastStatus: "Booked",
            reason: "Pending payment review");

        await db.SaveChangesAsync();
        await transaction.CommitAsync();
        return Ok(reservation.ToCustomerDto());
    }

    [HttpGet("{id:guid}/qr.svg")]
    [EnableRateLimiting("customer-read")]
    public async Task<IActionResult> GetQrSvg(Guid id)
    {
        if (!CustomerSessions.TryResolveActor(Request, User, out var sessionHash, out var customerId))
            return Unauthorized();
        var reservation = await db.Reservations
            .AsNoTracking()
            .Where(r => r.Id == id)
            .Select(r => new { r.QrToken, r.CustomerSessionId, r.CustomerId })
            .FirstOrDefaultAsync();
        if (reservation is null) return NotFound();
        var ownsByCustomer = customerId is Guid cId && reservation.CustomerId == cId;
        var ownsBySession = !string.IsNullOrEmpty(sessionHash) && CustomerSessions.Matches(reservation.CustomerSessionId, sessionHash);
        if (!ownsByCustomer && !ownsBySession) return Forbid();
        if (reservation.QrToken is null) return NotFound();

        using var generator = new QRCodeGenerator();
        using var data = generator.CreateQrCode(reservation.QrToken, QRCodeGenerator.ECCLevel.Q);
        var svg = new SvgQRCode(data).GetGraphic(8);
        return Content(svg, "image/svg+xml");
    }

    private static bool CanCustomerAccess(Reservation reservation, string sessionHash, Guid? customerId) =>
        (customerId is Guid cId && reservation.CustomerId == cId) ||
        (!string.IsNullOrEmpty(sessionHash) && CustomerSessions.Matches(reservation.CustomerSessionId, sessionHash));

    private static bool IsExpiredSlot(string date, int hour)
    {
        var now = DateTimeOffset.Now;
        if (!DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var slotDate))
            return false;

        var today = DateOnly.FromDateTime(now.DateTime);
        return slotDate < today || (slotDate == today && hour <= now.Hour);
    }

    private static bool IsValidSlot(string date, int fromHour, int toHour) =>
        DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out _) &&
        fromHour is >= 0 and <= 23 && toHour >= fromHour && toHour <= 23;

    private void DeletePrivatePaymentFile(string? storedPath)
    {
        if (string.IsNullOrWhiteSpace(storedPath) || storedPath.StartsWith('/') || storedPath.StartsWith("data:", StringComparison.OrdinalIgnoreCase)) return;
        var path = Path.Combine(env.ContentRootPath, "App_Data", "payment-screenshots", Path.GetFileName(storedPath));
        if (System.IO.File.Exists(path)) System.IO.File.Delete(path);
    }
}


