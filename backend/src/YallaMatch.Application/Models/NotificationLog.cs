namespace YallaMatch.Application.Models;

public sealed record NotificationLog(
    Guid Id,
    string RecipientPhone,
    string NotificationType,
    string Title,
    string Message,
    DateTimeOffset SentAtUtc,
    string DeliveryChannel,
    bool IsDelivered,
    string? ProviderStatus = null);
