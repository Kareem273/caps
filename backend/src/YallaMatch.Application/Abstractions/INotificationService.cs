using YallaMatch.Application.Models;

namespace YallaMatch.Application.Abstractions;

public interface INotificationService
{
    Task<NotificationLog> SendBookingConfirmationAsync(string customerPhone, string courtName, string date, int fromHour, int toHour, string qrToken);
    Task<NotificationLog> SendPaymentReminderAsync(string customerPhone, string trackingCode, int minutesRemaining);
    Task<NotificationLog> SendSlotCancelledAsync(string customerPhone, string courtName, string date, string reason);
    IReadOnlyList<NotificationLog> GetRecentNotificationLogs();
}
