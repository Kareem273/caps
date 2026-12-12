using System.Text.Json.Serialization;

namespace YallaMatch.Domain.Enums;

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum FriendlyTournamentStatus
{
    PendingActivation = 0,
    Open = 1,
    AlmostFull = 2,
    Full = 3,
    Ongoing = 4,
    Completed = 5,
    Cancelled = 6
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum TournamentTeamStatus
{
    AwaitingPaymentScreenshot = 1,
    PendingPaymentVerification = 2,
    Approved = 3,
    Rejected = 4,
    Withdrawn = 5
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum OpenMatchStatus
{
    Open = 1,
    ReadyForPayment = 2,
    Confirmed = 3,
    Cancelled = 4
}
