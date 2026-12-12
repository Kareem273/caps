using System.Data;
using System.Text.Json;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Application.Abstractions;
using YallaMatch.Contracts;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;


namespace YallaMatch.Infrastructure.Services;



/// <summary>
/// Central 1-hour slot locking engine shared across online customer holds,
/// offline walk-in bookings, maintenance blocks, payment approvals, and cancellations.
/// </summary>
public sealed class CourtSlotLockService(YallaMatchDbContext db) : ICourtSlotLockService
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public async Task<long> AcquireSlotsAsync(
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string allocationType,
        Guid ownerId,
        DateTimeOffset? holdExpiresAtUtc,
        string broadcastStatus,
        string? reason,
        CancellationToken ct = default)
    {
        var nowUtc = DateTimeOffset.UtcNow;
        var hours = Enumerable.Range(fromHour, toHour - fromHour + 1).OrderBy(h => h).ToArray();

        // Reclaim expired 10-minute holds inline so stale unpaid holds never block subsequent bookings.
        await ReclaimExpiredOverlappingHoldsAsync(courtId, date, hours, nowUtc, ct);

        foreach (var hour in hours)
        {
            db.CourtSlotUnits.Add(new CourtSlotUnit
            {
                CourtId = courtId,
                Date = date,
                Hour = hour,
                AllocationType = allocationType,
                OwnerId = ownerId,
                HoldExpiresAtUtc = holdExpiresAtUtc
            });
        }

        var version = await BumpScheduleVersionAsync(courtId, date, nowUtc, ct);
        EnqueueAvailabilityOutbox(courtId, date, fromHour, toHour, broadcastStatus, reason, version, nowUtc);
        return version;
    }

    public async Task<long> UpdateHoldExpiryAsync(
        Guid ownerId,
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string allocationType,
        DateTimeOffset? newHoldExpiresAtUtc,
        string broadcastStatus,
        string? reason,
        CancellationToken ct = default)
    {
        var nowUtc = DateTimeOffset.UtcNow;
        var units = await db.CourtSlotUnits
            .Where(u => u.OwnerId == ownerId)
            .ToListAsync(ct);

        foreach (var unit in units)
        {
            unit.AllocationType = allocationType;
            unit.HoldExpiresAtUtc = newHoldExpiresAtUtc;
        }

        var version = await BumpScheduleVersionAsync(courtId, date, nowUtc, ct);
        EnqueueAvailabilityOutbox(courtId, date, fromHour, toHour, broadcastStatus, reason, version, nowUtc);
        return version;
    }

    public async Task<long> ReleaseSlotsAsync(
        Guid ownerId,
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string? reason,
        CancellationToken ct = default)
    {
        var nowUtc = DateTimeOffset.UtcNow;
        var units = await db.CourtSlotUnits
            .Where(u => u.OwnerId == ownerId)
            .ToListAsync(ct);

        if (units.Count > 0)
        {
            db.CourtSlotUnits.RemoveRange(units);
        }

        var version = await BumpScheduleVersionAsync(courtId, date, nowUtc, ct);
        EnqueueAvailabilityOutbox(courtId, date, fromHour, toHour, "Available", reason, version, nowUtc);
        return version;
    }

    public async Task<int> SweepExpiredHoldsAsync(CancellationToken ct = default)
    {
        var nowUtc = DateTimeOffset.UtcNow;
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);

        var expiredUnits = await db.CourtSlotUnits
            .Where(u => u.HoldExpiresAtUtc != null && u.HoldExpiresAtUtc <= nowUtc)
            .ToListAsync(ct);

        if (expiredUnits.Count == 0)
        {
            return 0;
        }

        var byOwner = expiredUnits.GroupBy(u => u.OwnerId).ToList();
        foreach (var group in byOwner)
        {
            var reservation = await db.Reservations.FirstOrDefaultAsync(r => r.Id == group.Key, ct);
            if (reservation is not null && reservation.Status == ReservationStatus.AwaitingPaymentScreenshot)
            {
                reservation.Status = ReservationStatus.Cancelled;
                reservation.PaymentStatus = PaymentStatus.Rejected;
                reservation.RejectionReason = "Expired 10-minute payment hold.";
            }

            var first = group.First();
            var minH = group.Min(u => u.Hour);
            var maxH = group.Max(u => u.Hour);
            db.CourtSlotUnits.RemoveRange(group);

            var version = await BumpScheduleVersionAsync(first.CourtId, first.Date, nowUtc, ct);
            EnqueueAvailabilityOutbox(first.CourtId, first.Date, minH, maxH, "Available", "Hold expired", version, nowUtc);
        }

        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return byOwner.Count;
    }

    public static bool IsUniqueConstraintViolation(DbUpdateException ex) =>
        ex.InnerException is SqlException sqlEx && sqlEx.Number is 2601 or 2627;

    private async Task ReclaimExpiredOverlappingHoldsAsync(
        Guid courtId,
        string date,
        int[] hours,
        DateTimeOffset nowUtc,
        CancellationToken ct)
    {
        var expiredUnits = await db.CourtSlotUnits
            .Where(u => u.CourtId == courtId
                        && u.Date == date
                        && hours.Contains(u.Hour)
                        && u.HoldExpiresAtUtc != null
                        && u.HoldExpiresAtUtc <= nowUtc)
            .ToListAsync(ct);

        if (expiredUnits.Count == 0)
        {
            return;
        }

        var ownerIds = expiredUnits.Select(u => u.OwnerId).Distinct().ToList();
        var staleReservations = await db.Reservations
            .Where(r => ownerIds.Contains(r.Id) && r.Status == ReservationStatus.AwaitingPaymentScreenshot)
            .ToListAsync(ct);

        foreach (var stale in staleReservations)
        {
            stale.Status = ReservationStatus.Cancelled;
            stale.PaymentStatus = PaymentStatus.Rejected;
            stale.RejectionReason = "Expired 10-minute payment hold.";
        }

        // Remove all slot units owned by the expired holds (even non-overlapping hours of a multi-hour expired hold).
        var allUnitsForExpiredOwners = await db.CourtSlotUnits
            .Where(u => ownerIds.Contains(u.OwnerId))
            .ToListAsync(ct);

        foreach (var grp in allUnitsForExpiredOwners.GroupBy(u => new { u.OwnerId, u.CourtId, u.Date }))
        {
            var version = await BumpScheduleVersionAsync(grp.Key.CourtId, grp.Key.Date, nowUtc, ct);
            EnqueueAvailabilityOutbox(
                grp.Key.CourtId,
                grp.Key.Date,
                grp.Min(x => x.Hour),
                grp.Max(x => x.Hour),
                "Available",
                "Hold expired",
                version,
                nowUtc);
        }

        db.CourtSlotUnits.RemoveRange(allUnitsForExpiredOwners);
        await db.SaveChangesAsync(ct);
    }

    private async Task<long> BumpScheduleVersionAsync(Guid courtId, string date, DateTimeOffset nowUtc, CancellationToken ct)
    {
        var tracker = await db.CourtScheduleVersions
            .FirstOrDefaultAsync(v => v.CourtId == courtId && v.Date == date, ct);

        if (tracker is null)
        {
            tracker = new CourtScheduleVersion
            {
                CourtId = courtId,
                Date = date,
                Version = 1L,
                UpdatedAtUtc = nowUtc
            };
            db.CourtScheduleVersions.Add(tracker);
            return 1L;
        }

        tracker.Version++;
        tracker.UpdatedAtUtc = nowUtc;
        return tracker.Version;
    }

    private void EnqueueAvailabilityOutbox(
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string status,
        string? reason,
        long scheduleVersion,
        DateTimeOffset nowUtc)
    {
        var payload = new SlotStatusChangedPayload(
            courtId.ToString(),
            date,
            fromHour,
            toHour,
            status,
            reason,
            scheduleVersion,
            nowUtc);

        db.OutboxMessages.Add(new OutboxMessage
        {
            EventType = "SlotStatusChanged",
            GroupKey = $"court:{courtId}:{date}",
            PayloadJson = JsonSerializer.Serialize(payload, JsonOptions),
            OccurredAtUtc = nowUtc
        });
    }
    public bool IsUniqueConstraintViolation(Exception exception) =>
        exception is DbUpdateException dbEx && IsUniqueConstraintViolation(dbEx);
}

