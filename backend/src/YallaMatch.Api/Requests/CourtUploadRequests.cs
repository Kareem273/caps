using YallaMatch.Domain.Enums;

namespace YallaMatch.Api.Requests;

public sealed class CreateCourtImageRequest
{
    public string Name { get; init; } = "";
    public string Place { get; init; } = "";
    public decimal Price { get; init; }
    public string? LocationUrl { get; init; }
    public string? PaymentPhone { get; init; }
    public long? ManagerAccountId { get; init; }
    public CourtSportType SportType { get; init; } = CourtSportType.Football;
    public Guid? VenueId { get; init; }
    public IFormFile? Image { get; init; }
}

public sealed class UpdateCourtImageRequest
{
    public string? Name { get; init; }
    public string? Place { get; init; }
    public decimal Price { get; init; }
    public string? LocationUrl { get; init; }
    public string? PaymentPhone { get; init; }
    public long? ManagerAccountId { get; init; }
    public CourtSportType SportType { get; init; } = CourtSportType.Football;
    public IFormFile? Image { get; init; }
}
