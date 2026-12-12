using System.Collections.Concurrent;
using Microsoft.Extensions.Logging;
using YallaMatch.Application.Abstractions;
using YallaMatch.Application.Models;

namespace YallaMatch.Infrastructure.Services;

/// <summary>
/// Safe fallback notification service until real FCM/SMS gateway adapters are configured.
/// Never reports IsDelivered = true without an external provider confirmation.
/// </summary>
public class NotificationService(ILogger<NotificationService> logger) : INotificationService
{
    private static readonly ConcurrentQueue<NotificationLog> NotificationHistory = new();

    public Task<NotificationLog> SendBookingConfirmationAsync(string customerPhone, string courtName, string date, int fromHour, int toHour, string qrToken) =>
        RecordStubAsync(
            customerPhone,
            "BOOKING_CONFIRMED",
            "تم تأكيد حجزك في يلا ماتش",
            $"تم تأكيد حجزك لـ {courtName} يوم {date} من الساعة {fromHour}:00 إلى {toHour + 1}:00.");

    public Task<NotificationLog> SendPaymentReminderAsync(string customerPhone, string trackingCode, int minutesRemaining) =>
        RecordStubAsync(
            customerPhone,
            "PAYMENT_REMINDER",
            "تنبيه سداد الحجز",
            $"متبقي {minutesRemaining} دقيقة لرفع إيصال السداد لحجزك كود {trackingCode} قبل تحرير الموعد تلقائياً.");

    public Task<NotificationLog> SendSlotCancelledAsync(string customerPhone, string courtName, string date, string reason) =>
        RecordStubAsync(
            customerPhone,
            "BOOKING_CANCELLED",
            "إلغاء حجز الملعب",
            $"تم إلغاء حجز {courtName} بتاريخ {date}. السبب: {reason}.");

    public IReadOnlyList<NotificationLog> GetRecentNotificationLogs() => NotificationHistory.ToArray();

    private Task<NotificationLog> RecordStubAsync(string recipientPhone, string type, string title, string message)
    {
        var log = new NotificationLog(
            Id: Guid.NewGuid(),
            RecipientPhone: recipientPhone,
            NotificationType: type,
            Title: title,
            Message: message,
            SentAtUtc: DateTimeOffset.UtcNow,
            DeliveryChannel: "STUB_UNCONFIGURED",
            IsDelivered: false,
            ProviderStatus: "External FCM/SMS provider is not configured."
        );

        NotificationHistory.Enqueue(log);
        while (NotificationHistory.Count > 100)
            NotificationHistory.TryDequeue(out _);

        logger.LogInformation(
            "[Notification Stub] Recorded unconfigured notification {Type} for {Phone}; external delivery not attempted (IsDelivered=false).",
            type,
            recipientPhone);

        return Task.FromResult(log);
    }
}
