namespace YallaMatch.Application.Abstractions;

public interface ICourtSlotLockService
{
    Task<long> AcquireSlotsAsync(
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string allocationType,
        Guid ownerId,
        DateTimeOffset? holdExpiresAtUtc,
        string broadcastStatus,
        string? reason,
        CancellationToken ct = default);

    Task<long> UpdateHoldExpiryAsync(
        Guid ownerId,
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string allocationType,
        DateTimeOffset? newHoldExpiresAtUtc,
        string broadcastStatus,
        string? reason,
        CancellationToken ct = default);

    Task<long> ReleaseSlotsAsync(
        Guid ownerId,
        Guid courtId,
        string date,
        int fromHour,
        int toHour,
        string? reason,
        CancellationToken ct = default);

    Task<int> SweepExpiredHoldsAsync(CancellationToken ct = default);

    bool IsUniqueConstraintViolation(Exception exception);
}
