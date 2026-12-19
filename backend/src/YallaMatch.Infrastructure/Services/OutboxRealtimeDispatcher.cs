using System.Text.Json;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Application.Abstractions;
using YallaMatch.Contracts;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Infrastructure.Realtime;



namespace YallaMatch.Infrastructure.Services;

/// <summary>
/// Reliably publishes committed OutboxMessages to court and venue SignalR groups
/// and periodically sweeps expired 10-minute payment holds.
/// </summary>
public sealed class OutboxRealtimeDispatcher(
    IServiceScopeFactory scopeFactory,
    ILogger<OutboxRealtimeDispatcher> logger) : BackgroundService
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var cycle = 0;
        while (!stoppingToken.IsCancellationRequested)
        {
            var processed = 0;
            try
            {
                processed = await DispatchPendingBatchAsync(stoppingToken);
                if (cycle % 12 == 0)
                {
                    await using var scope = scopeFactory.CreateAsyncScope();
                    var lockService = scope.ServiceProvider.GetRequiredService<ICourtSlotLockService>();
                    await lockService.SweepExpiredHoldsAsync(stoppingToken);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                logger.LogError(ex, "Error in OutboxRealtimeDispatcher cycle.");
            }

            cycle++;
            // Only poll fast when actively draining a batch; otherwise sleep 5s to keep SQL Server light.
            await Task.Delay(processed > 0 ? TimeSpan.FromMilliseconds(250) : TimeSpan.FromSeconds(5), stoppingToken);
        }
    }

    public async Task<int> DispatchPendingBatchAsync(CancellationToken ct = default)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<YallaMatchDbContext>();
        var hub = scope.ServiceProvider.GetRequiredService<IHubContext<ScheduleHub>>();

        var pending = await db.OutboxMessages
            .Where(m => m.ProcessedAtUtc == null)
            .OrderBy(m => m.Id)
            .Take(50)
            .ToListAsync(ct);

        if (pending.Count == 0) return 0;

        foreach (var msg in pending)
        {
            try
            {
                if (msg.EventType == "SlotStatusChanged")
                {
                    var payload = JsonSerializer.Deserialize<SlotStatusChangedPayload>(msg.PayloadJson, JsonOptions);
                    if (payload is not null && Guid.TryParse(payload.CourtId, out var courtId))
                    {
                        await hub.Clients
                            .Group(ScheduleHub.CourtGroup(courtId, payload.Date))
                            .SendAsync("SlotStatusChanged", payload, ct);

                        var venueId = await db.Courts
                            .AsNoTracking()
                            .Where(c => c.Id == courtId)
                            .Select(c => c.VenueId)
                            .FirstOrDefaultAsync(ct);

                        if (venueId is Guid vId)
                        {
                            await hub.Clients
                                .Group(ScheduleHub.VenueGroup(vId, payload.Date))
                                .SendAsync("SlotStatusChanged", payload, ct);
                        }
                    }
                }

                msg.ProcessedAtUtc = DateTimeOffset.UtcNow;
            }
            catch (Exception ex)
            {
                msg.RetryCount++;
                logger.LogWarning(ex, "Failed dispatching OutboxMessage {Id}.", msg.Id);
            }
        }

        await db.SaveChangesAsync(ct);
        return pending.Count;
    }
}

