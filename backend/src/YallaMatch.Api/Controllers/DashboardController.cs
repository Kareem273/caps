using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Infrastructure.Persistence;



namespace YallaMatch.Api.Controllers;

[ApiController]
[Route("api/dashboard")]
[Authorize(Roles = "SuperAdmin,Admin,CourtOwner")]
public sealed class DashboardController(YallaMatchDbContext db, IVenueAuthorizationService venueAuth) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> GetDashboard()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.ViewDashboard);
        var today = DateOnly.FromDateTime(DateTime.Today).ToString("yyyy-MM-dd");

        var courtsQuery = db.Courts.AsNoTracking().Where(c => c.IsActive);
        var blocksQuery = db.CourtSlotBlocks.AsNoTracking().Where(b => string.Compare(b.Date, today) >= 0);

        if (accessible is not null)
        {
            courtsQuery = courtsQuery.Where(c => accessible.Contains(c.Id));
            blocksQuery = blocksQuery.Where(b => accessible.Contains(b.CourtId));
        }

        var blockedSlots = await blocksQuery.SumAsync(block => (int?)(block.ToHour - block.FromHour + 1)) ?? 0;
        return Ok(new
        {
            activeCourts = await courtsQuery.CountAsync(),
            blockedSlots
        });
    }

    [HttpGet("overview")]
    public async Task<IActionResult> GetOverview()
    {
        var accessible = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.ViewDashboard);
        var financialCourtIds = await venueAuth.GetAccessibleCourtIdsAsync(VenuePermission.ViewFinancials);
        var canSeeFinancials = financialCourtIds is null || financialCourtIds.Count > 0;

        var today = DateOnly.FromDateTime(DateTime.Today).ToString("yyyy-MM-dd");

        var reservationsQuery = db.Reservations.AsNoTracking();
        var courtsQuery = db.Courts.AsNoTracking().Where(c => c.IsActive);
        var blocksQuery = db.CourtSlotBlocks.AsNoTracking().Where(b => string.Compare(b.Date, today) >= 0);

        if (accessible is not null)
        {
            reservationsQuery = reservationsQuery.Where(r => accessible.Contains(r.CourtId));
            courtsQuery = courtsQuery.Where(c => accessible.Contains(c.Id));
            blocksQuery = blocksQuery.Where(b => accessible.Contains(b.CourtId));
        }

        var reservations = await reservationsQuery
            .OrderByDescending(r => r.CreatedAtUtc)
            .Select(r => new ReservationDto(
                r.Id,
                r.CourtId,
                r.Court != null ? r.Court.Name : null,
                r.Court != null ? r.Court.PaymentPhone : null,
                r.CustomerSessionId,
                r.CustomerName,
                r.CustomerPhone,
                r.Date,
                r.FromHour,
                r.ToHour,
                r.Price,
                r.Source.ToString(),
                r.Status.ToString(),
                r.PaymentStatus.ToString(),
                r.QrToken,
                r.TrackingCode,
                r.PaymentConfirmation != null ? $"/api/admin/reservations/{r.Id}/payment-screenshot" : null,
                r.CreatedAtUtc,
                r.RejectionReason,
                r.IsRecorded))
            .ToListAsync();

        var courts = await courtsQuery
            .OrderBy(c => c.Name)
            .Select(c => new
            {
                c.Id,
                c.VenueId,
                c.Name,
                place = c.Place,
                sportType = c.SportType,
                c.Price,
                locationUrl = c.LocationUrl,
                paymentPhone = c.PaymentPhone,
                managerAccountId = c.ManagerAccountId
            })
            .ToListAsync();

        List<RefundDto> refunds = [];
        if (canSeeFinancials)
        {
            var refundsQuery = db.RefundRecords.AsNoTracking();
            if (financialCourtIds is not null)
            {
                refundsQuery = refundsQuery.Where(r => financialCourtIds.Contains(r.Reservation.CourtId));
            }
            refunds = await refundsQuery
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
        }

        var blockedSlots = await blocksQuery.SumAsync(b => (int?)(b.ToHour - b.FromHour + 1)) ?? 0;
        var pendingRefundRequestsCount = canSeeFinancials
            ? reservations.Count(r => r.PaymentStatus == nameof(PaymentStatus.RefundRequested))
            : 0;

        return Ok(new
        {
            reservations,
            courts,
            refunds,
            summary = new
            {
                activeCourts = courts.Count,
                blockedSlots
            },
            pendingRefundRequestsCount
        });
    }
}

