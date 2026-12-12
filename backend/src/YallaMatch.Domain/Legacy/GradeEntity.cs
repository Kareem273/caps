namespace YallaMatch.Domain.Legacy;

public class GradeEntity
{
    public long Id { get; set; }
    public string GradeName { get; set; } = "";
    public long? AdminAccountId { get; set; }
}

