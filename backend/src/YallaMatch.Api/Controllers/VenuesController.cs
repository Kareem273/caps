using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Api.Requests;
using YallaMatch.Contracts;
using YallaMatch.Infrastructure.Persistence;

using YallaMatch.Infrastructure.Security;


namespace YallaMatch.Api.Controllers;

[ApiController]
[Route("api/venues")]
[Authorize(Roles = "SuperAdmin,Admin,CourtOwner")]
public sealed class VenuesController(YallaMatchDbContext db, IVenueAuthorizationService venueAuth) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> GetMyVenues()
    {
        var adminId = venueAuth.GetCallerAdminId();
        if (adminId is null) return Unauthorized();

        var role = Enum.TryParse<UserRole>(venueAuth.GetCallerRoleLabel(), true, out var parsed)
            ? parsed
            : UserRole.Admin;

        var (venues, _) = await venueAuth.GetCallerVenuesAsync(adminId.Value, role);
        return Ok(venues);
    }

    [HttpPost]
    public async Task<IActionResult> CreateVenue(CreateVenueRequest request)
    {
        var adminId = venueAuth.GetCallerAdminId();
        if (adminId is null) return Unauthorized();
        if (string.IsNullOrWhiteSpace(request.Name)) return BadRequest("Venue name is required.");

        var venue = new Venue
        {
            OwnerAdminId = adminId.Value,
            Name = request.Name.Trim(),
            Place = request.Place?.Trim(),
            TimeZoneId = string.IsNullOrWhiteSpace(request.TimeZoneId) ? "Africa/Cairo" : request.TimeZoneId.Trim()
        };

        db.Venues.Add(venue);
        db.VenueMemberships.Add(new VenueMembership
        {
            VenueId = venue.Id,
            AdminId = adminId.Value,
            Role = VenueRole.Owner,
            AssignedByAdminId = adminId.Value
        });

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = venue.Id,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "إنشاء مجمع ملاعب جديد (Create Venue)",
            Details = $"تم إنشاء مجمع الملاعب '{venue.Name}'",
            Category = "Venue",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        var perms = VenueRoleMatrix.GetPermissions(VenueRole.Owner).Select(p => p.ToString()).ToArray();
        return Created($"/api/venues/{venue.Id}", new VenueSummaryDto(
            venue.Id, venue.OwnerAdminId, venue.Name, venue.Place, venue.TimeZoneId, nameof(VenueRole.Owner), perms, true));
    }

    [HttpGet("{venueId:guid}/staff")]
    public async Task<IActionResult> GetVenueStaff(Guid venueId)
    {
        if (!await venueAuth.HasVenuePermissionAsync(venueId, VenuePermission.ManageStaff))
        {
            return Forbid();
        }

        var staff = await db.VenueMemberships
            .AsNoTracking()
            .Include(m => m.Admin)
            .Where(m => m.VenueId == venueId)
            .OrderBy(m => m.CreatedAtUtc)
            .Select(m => new VenueStaffDto(
                m.Id,
                m.VenueId,
                m.AdminId,
                m.Admin.Email,
                m.Role.ToString(),
                m.IsActive,
                m.CreatedAtUtc))
            .ToListAsync();

        return Ok(staff);
    }

    [HttpPost("{venueId:guid}/staff")]
    public async Task<IActionResult> AssignVenueStaff(Guid venueId, AssignVenueStaffRequest request)
    {
        if (!await venueAuth.HasVenuePermissionAsync(venueId, VenuePermission.ManageStaff))
        {
            return Forbid();
        }

        if (string.IsNullOrWhiteSpace(request.Email))
        {
            return BadRequest("Staff email is required.");
        }

        if (!Enum.TryParse<VenueRole>(request.VenueRole, ignoreCase: true, out var role))
        {
            return BadRequest("Invalid venue role. Allowed: Manager, ReceptionStaff, FinancialAuditor, Scorer.");
        }

        if (role == VenueRole.Owner && !venueAuth.IsSuperAdmin())
        {
            return Forbid();
        }

        var venue = await db.Venues.FirstOrDefaultAsync(v => v.Id == venueId && v.IsActive);
        if (venue is null) return NotFound("Venue not found.");

        var actorId = venueAuth.GetCallerAdminId() ?? venue.OwnerAdminId;
        var email = request.Email.Trim().ToLowerInvariant();
        var admin = await db.Admins.FirstOrDefaultAsync(a => a.Email.ToLower() == email);

        if (admin is null)
        {
            if (string.IsNullOrWhiteSpace(request.Password) || request.Password.Length < 8)
            {
                return BadRequest("A password of at least 8 characters is required when provisioning a new staff account.");
            }

            admin = new Admin { Email = email };
            db.Admins.Add(admin);
            db.LoginAccounts.Add(new LoginAccount
            {
                SubjectId = admin.Id,
                Email = email,
                PasswordHash = Passwords.Hash(request.Password),
                Role = UserRole.Admin
            });
        }
        else
        {
            var login = await db.LoginAccounts.FirstOrDefaultAsync(l => l.SubjectId == admin.Id);
            if (login is not null)
            {
                login.IsActive = true;
                if (!string.IsNullOrWhiteSpace(request.Password) && request.Password.Length >= 8)
                {
                    login.PasswordHash = Passwords.Hash(request.Password);
                }
            }
        }

        var membership = await db.VenueMemberships
            .FirstOrDefaultAsync(m => m.VenueId == venueId && m.AdminId == admin.Id);

        if (membership is null)
        {
            membership = new VenueMembership
            {
                VenueId = venueId,
                AdminId = admin.Id,
                Role = role,
                IsActive = true,
                AssignedByAdminId = actorId
            };
            db.VenueMemberships.Add(membership);
        }
        else
        {
            membership.Role = role;
            membership.IsActive = true;
            membership.AssignedByAdminId = actorId;
        }

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = venueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "تعيين موظف للمنشأة (Assign Staff)",
            Details = $"تم تعيين {email} بدور {role} على منشأة {venue.Name}",
            Category = "Staff",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        return Ok(new VenueStaffDto(membership.Id, venueId, admin.Id, admin.Email, membership.Role.ToString(), membership.IsActive, membership.CreatedAtUtc));
    }

    [HttpDelete("{venueId:guid}/staff/{adminId:guid}")]
    public async Task<IActionResult> RevokeVenueStaff(Guid venueId, Guid adminId)
    {
        if (!await venueAuth.HasVenuePermissionAsync(venueId, VenuePermission.ManageStaff))
        {
            return Forbid();
        }

        var venue = await db.Venues.FirstOrDefaultAsync(v => v.Id == venueId);
        if (venue is null) return NotFound("Venue not found.");
        if (venue.OwnerAdminId == adminId) return BadRequest("Cannot revoke the primary venue owner.");

        var membership = await db.VenueMemberships
            .Include(m => m.Admin)
            .FirstOrDefaultAsync(m => m.VenueId == venueId && m.AdminId == adminId);
        if (membership is null) return NotFound("Staff membership not found.");

        membership.IsActive = false;

        // Disable login if this staff member has no remaining active venue memberships.
        var hasOtherActive = await db.VenueMemberships
            .AnyAsync(m => m.AdminId == adminId && m.VenueId != venueId && m.IsActive);
        if (!hasOtherActive)
        {
            var login = await db.LoginAccounts.FirstOrDefaultAsync(l => l.SubjectId == adminId && l.Role == UserRole.Admin);
            if (login is not null) login.IsActive = false;
        }

        db.AuditLogs.Add(new AuditLog
        {
            VenueId = venueId,
            AdminEmail = venueAuth.GetCallerEmail(),
            AdminRole = venueAuth.GetCallerRoleLabel(),
            Action = "إلغاء صلاحية موظف (Revoke Staff)",
            Details = $"تم إيقاف حساب الموظف {membership.Admin.Email} من منشأة {venue.Name}",
            Category = "Staff",
            Timestamp = DateTimeOffset.UtcNow
        });

        await db.SaveChangesAsync();
        return NoContent();
    }
}

