namespace YallaMatch.Domain.Entities;

public sealed class TournamentMatch
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid TournamentId { get; set; }
    public FriendlyTournament Tournament { get; set; } = null!;
    public int RoundNumber { get; set; } = 1;
    public string MatchLabel { get; set; } = "Match 1";
    public string HomeTeamName { get; set; } = "";
    public string AwayTeamName { get; set; } = "";
    public string Date { get; set; } = "";
    public int FromHour { get; set; }
    public int ToHour { get; set; }
    public bool IsScheduled { get; set; }
    public bool IsCompleted { get; set; }
    public int? HomeScore { get; set; }
    public int? AwayScore { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}
