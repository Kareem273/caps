namespace YallaMatch.Domain.Legacy;

public class Employee
{
    public long Id { get; set; }
    public string Name { get; set; } = "";
    public string Email { get; set; } = "";
    public string Phone { get; set; } = "";
    public long EmployeeLevelId { get; set; }
    public bool IsActive { get; set; } = true;
}

