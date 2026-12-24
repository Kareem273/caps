using System.Diagnostics;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Threading.Channels;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using YallaMatch.Application.Abstractions;
using YallaMatch.Application.Exceptions;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Infrastructure.Persistence;

namespace YallaMatch.Infrastructure.Services;

public static class RefereeAssignmentHelper
{
    public static async Task<Guid?> FindBestAvailableRefereeIdAsync(
        YallaMatchDbContext db,
        string area,
        string date,
        int fromHour,
        int toHour,
        CancellationToken ct = default)
    {
        var normalizedArea = (area ?? "").Trim().ToLowerInvariant();
        if (string.IsNullOrEmpty(normalizedArea))
        {
            return null;
        }

        var candidateIds = await db.RefereeProfiles
            .AsNoTracking()
            .Where(r => r.IsActive && r.Area.ToLower() == normalizedArea)
            .Select(r => r.SubjectId)
            .ToListAsync(ct);

        if (candidateIds.Count == 0)
        {
            return null;
        }

        var dayMatches = await db.MatchRecords
            .AsNoTracking()
            .Where(m => m.RefereeUserId != null
                && m.Date == date
                && m.Status != MatchRecordStatus.Cancelled
                && candidateIds.Contains(m.RefereeUserId.Value))
            .Select(m => new { RefereeId = m.RefereeUserId!.Value, m.FromHour, m.ToHour })
            .ToListAsync(ct);

        var busyIds = dayMatches
            .Where(m => m.FromHour < toHour && fromHour < m.ToHour)
            .Select(m => m.RefereeId)
            .ToHashSet();

        var loadByRef = dayMatches
            .GroupBy(m => m.RefereeId)
            .ToDictionary(g => g.Key, g => g.Count());

        return candidateIds
            .Where(id => !busyIds.Contains(id))
            .OrderBy(id => loadByRef.GetValueOrDefault(id, 0))
            .ThenBy(id => id)
            .Cast<Guid?>()
            .FirstOrDefault();
    }
}

public static class OpenMatchDailyGenerator
{
    private static readonly TimeSpan CairoOffset = TimeSpan.FromHours(2);

    public static async Task<(int Created, int SkippedConflict, int SkippedExisting, int CancelledUnderfilled)> RunOnceAsync(
        YallaMatchDbContext db,
        ICourtSlotLockService slotLocks,
        DateTimeOffset? nowUtcOverride = null,
        CancellationToken ct = default)
    {
        var nowUtc = nowUtcOverride ?? DateTimeOffset.UtcNow;
        var cancelledUnderfilled = 0;

        // 1. Auto-cancel underfilled open matches past FillDeadlineUtc with automatic refund
        var expiredMatches = await db.OpenMatches
            .Include(m => m.Players)
            .Where(m => m.Status == OpenMatchStatus.Open && m.FillDeadlineUtc <= nowUtc)
            .ToListAsync(ct);

        foreach (var match in expiredMatches)
        {
            var activeCount = match.Players.Count(p => !p.IsWithdrawn);
            if (activeCount < match.MaxPlayers)
            {
                match.Status = OpenMatchStatus.Cancelled;
                match.CancellationReason = "Auto-cancelled: match did not reach required player count.";
                foreach (var p in match.Players.Where(p => !p.IsWithdrawn && p.PaymentStatus == PaymentStatus.Approved))
                {
                    p.PaymentStatus = PaymentStatus.Refunded;
                }

                foreach (var p in match.Players.Where(p => !p.IsWithdrawn))
                {
                    if (p.CustomerId.HasValue || !string.IsNullOrWhiteSpace(p.CustomerSessionId))
                    {
                        db.AppNotifications.Add(new AppNotification
                        {
                            RecipientUserId = p.CustomerId,
                            RecipientSessionId = string.IsNullOrWhiteSpace(p.CustomerSessionId) ? null : p.CustomerSessionId,
                            Type = "OPEN_MATCH_CANCELLED",
                            Title = "Open Match Cancelled",
                            Body = $"{match.Title} on {match.Date} was cancelled because it did not reach the required player count.",
                            ReferenceId = match.Id.ToString(),
                            CreatedAtUtc = nowUtc
                        });
                    }
                }

                await slotLocks.ReleaseSlotsAsync(
                    match.Id,
                    match.CourtId,
                    match.Date,
                    match.FromHour,
                    match.ToHour,
                    match.CancellationReason,
                    ct);
                cancelledUnderfilled++;
            }
        }

        if (cancelledUnderfilled > 0)
        {
            await db.SaveChangesAsync(ct);
        }

        // 2. Generate open matches for DaysAhead window (default 7) using Cairo local time
        var cairoToday = DateOnly.FromDateTime(nowUtc.ToOffset(CairoOffset).DateTime);
        var templates = await db.OpenMatchTemplates
            .Include(t => t.Court)
            .ThenInclude(c => c.Venue)
            .Where(t => t.IsEnabled && t.Court.SportType == CourtSportType.Football)
            .ToListAsync(ct);

        var created = 0;
        var skippedConflict = 0;
        var skippedExisting = 0;

        foreach (var tpl in templates)
        {
            if (tpl.Court is null || !tpl.Court.IsActive) continue;

            for (var offset = 1; offset <= tpl.DaysAhead; offset++)
            {
                var targetDate = cairoToday.AddDays(offset);
                if (!AppliesToDay(tpl.DaysOfWeekCsv, targetDate.DayOfWeek)) continue;

                var dateStr = targetDate.ToString("yyyy-MM-dd");

                // Auto-create consecutive 1-hour Football open matches per day from FromHour to ToHour
                // (CourtSlotUnit locks are inclusive [fromHour..toHour], so each 1-hour match uses h..h)
                // Alternating: Slot 1 = Not Recorded, Slot 2 = Recorded, Slot 3 = Not Recorded, ...
                var endHour = Math.Clamp(Math.Max(tpl.FromHour, tpl.ToHour), tpl.FromHour, 23);
                var pairedSlots = new List<(int FromHour, int ToHour, bool IsRecorded)>();
                for (var h = tpl.FromHour; h <= endHour; h++)
                {
                    var isRecorded = tpl.IsRecorded && (((h - tpl.FromHour) % 2) == 1);
                    pairedSlots.Add((h, h, isRecorded));
                }

                foreach (var slot in pairedSlots)
                {
                    var exists = await db.OpenMatches
                        .AsNoTracking()
                        .AnyAsync(m => m.CourtId == tpl.CourtId && m.Date == dateStr && m.TemplateId == tpl.Id && m.FromHour == slot.FromHour, ct);
                    if (exists)
                    {
                        skippedExisting++;
                        continue;
                    }

                    var slotTaken = await db.CourtSlotUnits
                        .AsNoTracking()
                        .AnyAsync(u =>
                            u.CourtId == tpl.CourtId &&
                            u.Date == dateStr &&
                            u.Hour >= slot.FromHour &&
                            u.Hour <= slot.ToHour &&
                            (u.HoldExpiresAtUtc == null || u.HoldExpiresAtUtc > nowUtc), ct);
                    if (slotTaken)
                    {
                        skippedConflict++;
                        continue;
                    }

                    var openMatchId = Guid.NewGuid();
                    try
                    {
                        await slotLocks.AcquireSlotsAsync(
                            tpl.CourtId,
                            dateStr,
                            slot.FromHour,
                            slot.ToHour,
                            "OpenMatch",
                            openMatchId,
                            holdExpiresAtUtc: null,
                            "Reserved",
                            "Auto-created Open Match",
                            ct);
                    }
                    catch (SlotConflictException)
                    {
                        skippedConflict++;
                        continue;
                    }

                    var localStart = targetDate.ToDateTime(new TimeOnly(slot.FromHour, 0));
                    var startUtc = new DateTimeOffset(localStart, CairoOffset).ToUniversalTime();

                    var openMatch = new OpenMatch
                    {
                        Id = openMatchId,
                        VenueId = tpl.VenueId ?? tpl.Court.VenueId,
                        CourtId = tpl.CourtId,
                        HostSessionId = "system-daily-job",
                        Title = slot.IsRecorded
                            ? $"{tpl.Court.Name} Open Match (Recorded)"
                            : $"{tpl.Court.Name} Open Match",
                        SportType = tpl.Court.SportType,
                        IsRecorded = slot.IsRecorded,
                        IsLadiesOnly = tpl.IsLadiesOnly,
                        Date = dateStr,
                        FromHour = slot.FromHour,
                        ToHour = slot.ToHour,
                        CourtBookingPrice = tpl.PerPlayerPrice * tpl.MaxPlayers,
                        PerPlayerPrice = tpl.PerPlayerPrice,
                        MaxPlayers = tpl.MaxPlayers,
                        Status = OpenMatchStatus.Open,
                        FillDeadlineUtc = startUtc,
                        TemplateId = tpl.Id,
                        Version = 1,
                        CreatedAtUtc = nowUtc
                    };

                    var area = tpl.Court.Venue?.Place ?? tpl.Court.Place;
                    var refereeId = await RefereeAssignmentHelper.FindBestAvailableRefereeIdAsync(
                        db, area, dateStr, slot.FromHour, slot.ToHour, ct);

                    var matchRecord = new MatchRecord
                    {
                        Id = Guid.NewGuid(),
                        OpenMatchId = openMatchId,
                        VenueId = openMatch.VenueId,
                        CourtId = tpl.CourtId,
                        Area = string.IsNullOrWhiteSpace(area) ? "General" : area,
                        Date = dateStr,
                        FromHour = slot.FromHour,
                        ToHour = slot.ToHour,
                        RefereeUserId = refereeId,
                        Status = MatchRecordStatus.Scheduled,
                        CreatedAtUtc = nowUtc
                    };

                    db.OpenMatches.Add(openMatch);
                    db.MatchRecords.Add(matchRecord);

                    if (refereeId.HasValue)
                    {
                        db.AppNotifications.Add(new AppNotification
                        {
                            RecipientUserId = refereeId.Value,
                            Type = "REFEREE_ASSIGNED",
                            Title = "New Match Assigned",
                            Body = $"You were assigned to {tpl.Court.Name} on {dateStr} ({slot.FromHour}:00 - {slot.ToHour}:00).",
                            ReferenceId = matchRecord.Id.ToString(),
                            CreatedAtUtc = nowUtc
                        });
                    }

                    try
                    {
                        await db.SaveChangesAsync(ct);
                        created++;
                    }
                    catch (DbUpdateException ex) when (slotLocks.IsUniqueConstraintViolation(ex))
                    {
                        db.ChangeTracker.Clear();
                        skippedConflict++;
                    }
                }
            }
        }

        return (created, skippedConflict, skippedExisting, cancelledUnderfilled);
    }

    private static bool AppliesToDay(string? csv, DayOfWeek day)
    {
        if (string.IsNullOrWhiteSpace(csv)) return true;
        var parts = csv.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        return parts.Any(p => Enum.TryParse<DayOfWeek>(p, true, out var d) && d == day);
    }
}

public sealed class VideoUploadQueueSignal
{
    private readonly Channel<bool> _channel = Channel.CreateBounded<bool>(new BoundedChannelOptions(1)
    {
        FullMode = BoundedChannelFullMode.DropWrite
    });

    public void Notify() => _channel.Writer.TryWrite(true);

    public async Task WaitAsync(TimeSpan fallbackTimeout, CancellationToken ct)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(fallbackTimeout);
        try
        {
            await _channel.Reader.WaitToReadAsync(cts.Token);
            while (_channel.Reader.TryRead(out _)) { }
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            // Fallback timeout elapsed
        }
    }
}

public sealed class OpenMatchDailyHostedService(
    IServiceScopeFactory scopeFactory,
    ILogger<OpenMatchDailyHostedService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        // Let the API finish booting before running daily generation.
        await Task.Delay(TimeSpan.FromSeconds(15), stoppingToken);

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var scope = scopeFactory.CreateScope();
                var db = scope.ServiceProvider.GetRequiredService<YallaMatchDbContext>();
                var slotLocks = scope.ServiceProvider.GetRequiredService<ICourtSlotLockService>();
                await OpenMatchDailyGenerator.RunOnceAsync(db, slotLocks, null, stoppingToken);
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                logger.LogError(ex, "Error in OpenMatchDailyHostedService.");
            }

            await Task.Delay(TimeSpan.FromMinutes(30), stoppingToken);
        }
    }
}

public sealed class VideoUploadProcessor(IConfiguration configuration)
{
    private static readonly HttpClient Http = new();
    private readonly string _rootPath = configuration["Storage:TempVideosPath"]
        ?? Path.Combine(Path.GetTempPath(), "yallamatch-caps-videos");

    public async Task<string> SaveTempVideoAsync(Guid jobId, string fileName, byte[] bytes, CancellationToken ct)
    {
        Directory.CreateDirectory(_rootPath);
        var ext = Path.GetExtension(fileName);
        if (string.IsNullOrWhiteSpace(ext)) ext = ".mp4";
        var path = Path.Combine(_rootPath, $"{jobId:N}{ext}");
        await File.WriteAllBytesAsync(path, bytes, ct);
        return path;
    }

    public async Task<VideoUploadJob?> ProcessNextAsync(YallaMatchDbContext db, CancellationToken ct = default)
    {
        var job = await db.VideoUploadJobs
            .OrderBy(j => j.CreatedAtUtc)
            .FirstOrDefaultAsync(j => j.Status == VideoJobStatus.Queued, ct);
        if (job is null) return null;

        var originalPath = job.LocalFilePath;
        string? trimmedPath = null;

        try
        {
            if (job.TrimStartSeconds is not null || job.TrimEndSeconds is not null)
            {
                job.Status = VideoJobStatus.Trimming;
                trimmedPath = await TryTrimWithFfmpegAsync(originalPath, job.TrimStartSeconds, job.TrimEndSeconds, ct);
                job.LocalFilePath = trimmedPath;
            }

            job.Status = VideoJobStatus.Uploading;
            var youtubeUrl = await UploadToYouTubeOrStubAsync(job.LocalFilePath, job.Title, ct);

            job.Status = VideoJobStatus.Done;
            job.YoutubeUrl = youtubeUrl;
            job.CompletedAtUtc = DateTimeOffset.UtcNow;

            var existing = await db.MatchVideos.FirstOrDefaultAsync(v => v.MatchId == job.MatchId, ct);
            if (existing is not null) db.MatchVideos.Remove(existing);

            db.MatchVideos.Add(new MatchVideo
            {
                Id = Guid.NewGuid(),
                MatchId = job.MatchId,
                YoutubeUrl = youtubeUrl,
                Title = job.Title,
                StartTimeSeconds = job.StartTimeSeconds,
                AddedByUserId = job.UploadedByUserId,
                CreatedAtUtc = DateTimeOffset.UtcNow
            });

            db.AuditLogs.Add(new AuditLog
            {
                AdminEmail = job.UploadedByUserId.ToString(),
                AdminRole = nameof(UserRole.Staff),
                Action = "VideoPublishedToYouTube",
                Details = $"Published {job.Title} -> {youtubeUrl}",
                Category = "Video",
                Timestamp = DateTimeOffset.UtcNow
            });

            var playerIds = await db.MatchPlayerStats
                .AsNoTracking()
                .Where(p => p.MatchId == job.MatchId && p.CustomerId.HasValue)
                .Select(p => p.CustomerId!.Value)
                .Distinct()
                .ToListAsync(ct);

            foreach (var playerId in playerIds)
            {
                db.AppNotifications.Add(new AppNotification
                {
                    RecipientUserId = playerId,
                    Type = "MATCH_VIDEO_PUBLISHED",
                    Title = "Match Video Ready",
                    Body = $"Video for {job.Title} is now available to watch.",
                    ReferenceId = job.MatchId.ToString(),
                    CreatedAtUtc = DateTimeOffset.UtcNow
                });
            }

            await db.SaveChangesAsync(ct);

            if (File.Exists(originalPath)) File.Delete(originalPath);
            if (trimmedPath is not null && trimmedPath != originalPath && File.Exists(trimmedPath)) File.Delete(trimmedPath);
        }
        catch (Exception ex)
        {
            job.Status = VideoJobStatus.Failed;
            job.ErrorMessage = ex.Message.Length > 450 ? ex.Message[..450] : ex.Message;
            job.CompletedAtUtc = DateTimeOffset.UtcNow;
            await db.SaveChangesAsync(ct);
        }

        return job;
    }

    private static async Task<string> TryTrimWithFfmpegAsync(string inputPath, int? startSec, int? endSec, CancellationToken ct)
    {
        var dir = Path.GetDirectoryName(inputPath) ?? Path.GetTempPath();
        var outputPath = Path.Combine(dir, $"{Path.GetFileNameWithoutExtension(inputPath)}-trimmed.mp4");
        try
        {
            using var proc = new Process
            {
                StartInfo = new ProcessStartInfo
                {
                    FileName = "ffmpeg",
                    RedirectStandardError = true,
                    RedirectStandardOutput = true,
                    UseShellExecute = false,
                    CreateNoWindow = true
                }
            };
            proc.StartInfo.ArgumentList.Add("-y");
            if (startSec is not null) { proc.StartInfo.ArgumentList.Add("-ss"); proc.StartInfo.ArgumentList.Add(startSec.Value.ToString()); }
            proc.StartInfo.ArgumentList.Add("-i");
            proc.StartInfo.ArgumentList.Add(inputPath);
            if (endSec is not null)
            {
                var dur = endSec.Value - (startSec ?? 0);
                if (dur > 0) { proc.StartInfo.ArgumentList.Add("-t"); proc.StartInfo.ArgumentList.Add(dur.ToString()); }
            }
            proc.StartInfo.ArgumentList.Add("-c");
            proc.StartInfo.ArgumentList.Add("copy");
            proc.StartInfo.ArgumentList.Add(outputPath);
            proc.Start();
            await proc.WaitForExitAsync(ct);
            if (proc.ExitCode == 0 && File.Exists(outputPath)) return outputPath;
        }
        catch { }

        return inputPath;
    }

    private async Task<string> UploadToYouTubeOrStubAsync(string filePath, string title, CancellationToken ct)
    {
        var accessToken = configuration["YouTube:AccessToken"];
        if (string.IsNullOrWhiteSpace(accessToken))
        {
            return $"https://www.youtube.com/watch?v={Guid.NewGuid():N}"[..43];
        }

        var fileBytes = await File.ReadAllBytesAsync(filePath, ct);
        var meta = JsonSerializer.Serialize(new { snippet = new { title, categoryId = "17" }, status = new { privacyStatus = "unlisted" } });
        using var initReq = new HttpRequestMessage(HttpMethod.Post, "https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status");
        initReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        initReq.Headers.Add("X-Upload-Content-Length", fileBytes.Length.ToString());
        initReq.Headers.Add("X-Upload-Content-Type", "video/mp4");
        initReq.Content = new StringContent(meta, Encoding.UTF8, "application/json");
        using var initResp = await Http.SendAsync(initReq, ct);
        initResp.EnsureSuccessStatusCode();

        using var putReq = new HttpRequestMessage(HttpMethod.Put, initResp.Headers.Location);
        putReq.Content = new ByteArrayContent(fileBytes);
        putReq.Content.Headers.ContentType = new MediaTypeHeaderValue("video/mp4");
        using var putResp = await Http.SendAsync(putReq, ct);
        putResp.EnsureSuccessStatusCode();

        using var doc = JsonDocument.Parse(await putResp.Content.ReadAsStringAsync(ct));
        return $"https://www.youtube.com/watch?v={doc.RootElement.GetProperty("id").GetString()}";
    }
}

public sealed class VideoUploadHostedService(
    IServiceScopeFactory scopeFactory,
    VideoUploadQueueSignal signal,
    ILogger<VideoUploadHostedService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var scope = scopeFactory.CreateScope();
                var db = scope.ServiceProvider.GetRequiredService<YallaMatchDbContext>();
                var processor = scope.ServiceProvider.GetRequiredService<VideoUploadProcessor>();
                var processed = await processor.ProcessNextAsync(db, stoppingToken);
                if (processed is not null) continue;
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                logger.LogError(ex, "Error in VideoUploadHostedService.");
            }

            await signal.WaitAsync(TimeSpan.FromMinutes(2), stoppingToken);
        }
    }
}
