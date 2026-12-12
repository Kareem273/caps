namespace YallaMatch.Domain.Enums;

public enum VenueRole
{
    Owner = 0,
    Manager = 1,
    ReceptionStaff = 2,
    FinancialAuditor = 3,
    Scorer = 4
}

public enum VenuePermission
{
    ViewDashboard,
    ViewFinancials,
    VerifyPayments,
    ProcessRefunds,
    ManageSlots,
    CheckInPlayers,
    ManageCourts,
    ManageStaff,
    ExportReports
}

public static class VenueRoleMatrix
{
    private static readonly Dictionary<VenueRole, HashSet<VenuePermission>> Map = new()
    {
        [VenueRole.Owner] = Enum.GetValues<VenuePermission>().ToHashSet(),
        [VenueRole.Manager] =
        [
            VenuePermission.ViewDashboard,
            VenuePermission.ViewFinancials,
            VenuePermission.VerifyPayments,
            VenuePermission.ProcessRefunds,
            VenuePermission.ManageSlots,
            VenuePermission.CheckInPlayers,
            VenuePermission.ManageCourts,
            VenuePermission.ExportReports
        ],
        [VenueRole.ReceptionStaff] =
        [
            VenuePermission.ViewDashboard,
            VenuePermission.ManageSlots,
            VenuePermission.CheckInPlayers
        ],
        [VenueRole.FinancialAuditor] =
        [
            VenuePermission.ViewDashboard,
            VenuePermission.ViewFinancials,
            VenuePermission.VerifyPayments,
            VenuePermission.ProcessRefunds,
            VenuePermission.ExportReports
        ],
        [VenueRole.Scorer] =
        [
            VenuePermission.ViewDashboard
        ]
    };

    public static bool HasPermission(VenueRole role, VenuePermission permission) =>
        Map.TryGetValue(role, out var perms) && perms.Contains(permission);

    public static IReadOnlyCollection<VenuePermission> GetPermissions(VenueRole role) =>
        Map.TryGetValue(role, out var perms) ? perms : [];
}
