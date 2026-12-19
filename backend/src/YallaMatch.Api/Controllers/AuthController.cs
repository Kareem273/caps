using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using YallaMatch.Api.Requests;
using YallaMatch.Contracts;
using YallaMatch.Infrastructure.Persistence;

using YallaMatch.Infrastructure.Security;


namespace YallaMatch.Api.Controllers;

[ApiController]
[Route("api/auth")]
public sealed class AuthController(
    YallaMatchDbContext db,
    IConfiguration config,
    IVenueAuthorizationService venueAuth,
    ILogger<AuthController> logger) : ControllerBase
{
    [HttpPost("admin/login")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> AdminLogin(LoginRequest request)
    {
        try
        {
            if (string.IsNullOrWhiteSpace(request?.Email) || string.IsNullOrWhiteSpace(request?.Password))
            {
                return BadRequest(new { message = "البريد الإلكتروني وكلمة المرور مطلوبة." });
            }

            var email = request.Email.Trim().ToLowerInvariant();
            var account = await db.LoginAccounts.FirstOrDefaultAsync(a =>
                a.Email.ToLower() == email &&
                (a.Role == UserRole.Admin ||
                 a.Role == UserRole.SuperAdmin ||
                 a.Role == UserRole.CourtOwner ||
                 a.Role == UserRole.Staff ||
                 a.Role == UserRole.Referee) &&
                a.IsActive);

            if (account is null || !Passwords.Verify(request.Password, account.PasswordHash))
            {
                return Unauthorized(new { message = "البريد الإلكتروني أو كلمة المرور غير صحيحة." });
            }

            if (Passwords.NeedsRehash(account.PasswordHash))
            {
                account.PasswordHash = Passwords.Hash(request.Password);
            }

            var token = Tokens.Create(account.SubjectId.ToString(), account.Email, account.Role, config);
            var (venues, permissions) = await venueAuth.GetCallerVenuesAsync(account.SubjectId, account.Role);

            db.AuditLogs.Add(new AuditLog
            {
                VenueId = venues.FirstOrDefault()?.VenueId,
                AdminEmail = account.Email,
                AdminRole = account.Role.ToString(),
                Action = "تسجيل دخول (Staff/Owner Login)",
                Details = $"قام {account.Email} بتسجيل الدخول إلى لوحة التحكم",
                Category = "Auth",
                Timestamp = DateTimeOffset.UtcNow
            });
            await db.SaveChangesAsync();

            return Ok(new
            {
                id = account.SubjectId,
                email = account.Email,
                role = account.Role.ToString(),
                venues,
                permissions,
                token
            });
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Admin login failed for {Email}", request?.Email);
            return StatusCode(500, new { message = "حدث خطأ داخلي. حاول مرة أخرى لاحقاً." });
        }
    }

    [HttpPost("owner/register")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> RegisterVenueOwner(RegisterOwnerRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.Email) || string.IsNullOrWhiteSpace(request.Password) || string.IsNullOrWhiteSpace(request.VenueName))
        {
            return BadRequest(new { message = "Email, password, and venue name are required." });
        }

        if (request.Password.Length < 8)
        {
            return BadRequest(new { message = "Password must be at least 8 characters." });
        }

        var email = request.Email.Trim().ToLowerInvariant();
        if (await db.LoginAccounts.AnyAsync(a => a.Email.ToLower() == email))
        {
            return Conflict(new { message = "An account with this email already exists." });
        }

        var admin = new Admin { Email = email };
        var login = new LoginAccount
        {
            SubjectId = admin.Id,
            Email = email,
            PasswordHash = Passwords.Hash(request.Password),
            Role = UserRole.CourtOwner
        };
        var venue = new Venue
        {
            OwnerAdminId = admin.Id,
            Name = request.VenueName.Trim(),
            Place = request.Place?.Trim(),
            TimeZoneId = string.IsNullOrWhiteSpace(request.TimeZoneId) ? "Africa/Cairo" : request.TimeZoneId.Trim()
        };
        var membership = new VenueMembership
        {
            VenueId = venue.Id,
            AdminId = admin.Id,
            Role = VenueRole.Owner,
            AssignedByAdminId = admin.Id
        };

        db.Admins.Add(admin);
        db.LoginAccounts.Add(login);
        db.Venues.Add(venue);
        db.VenueMemberships.Add(membership);
        await db.SaveChangesAsync();

        var token = Tokens.Create(admin.Id.ToString(), admin.Email, UserRole.CourtOwner, config);
        var (venues, permissions) = await venueAuth.GetCallerVenuesAsync(admin.Id, UserRole.CourtOwner);

        return Created($"/api/venues/{venue.Id}", new
        {
            id = admin.Id,
            email = admin.Email,
            role = UserRole.CourtOwner.ToString(),
            venues,
            permissions,
            token
        });
    }

    [HttpGet("me")]
    [Authorize(Roles = "SuperAdmin,Admin,CourtOwner")]
    public async Task<IActionResult> Me()
    {
        var adminId = venueAuth.GetCallerAdminId();
        if (adminId is null) return Unauthorized();

        var roleText = venueAuth.GetCallerRoleLabel();
        var role = Enum.TryParse<UserRole>(roleText, true, out var parsed) ? parsed : UserRole.Admin;
        var (venues, permissions) = await venueAuth.GetCallerVenuesAsync(adminId.Value, role);

        return Ok(new
        {
            id = adminId.Value,
            email = venueAuth.GetCallerEmail(),
            role = role.ToString(),
            venues,
            permissions
        });
    }

    [HttpPost("customer/register")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> RegisterCustomer(CustomerRegisterRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.Name) ||
            string.IsNullOrWhiteSpace(request.Phone) ||
            string.IsNullOrWhiteSpace(request.Email) ||
            string.IsNullOrWhiteSpace(request.Password))
        {
            return BadRequest(new { message = "الاسم ورقم الهاتف والبريد الإلكتروني وكلمة المرور مطلوبة." });
        }

        if (request.Password.Length < 8)
        {
            return BadRequest(new { message = "كلمة المرور يجب أن تكون 8 أحرف على الأقل." });
        }

        var email = request.Email.Trim().ToLowerInvariant();
        if (await db.LoginAccounts.AnyAsync(a => a.Email.ToLower() == email) ||
            await db.Customers.AnyAsync(c => c.Email != null && c.Email.ToLower() == email))
        {
            return Conflict(new { message = "هذا البريد الإلكتروني مسجل بالفعل." });
        }

        var hasGuestSession = CustomerSessions.TryGetHash(Request, out var guestSessionHash);
        var customer = new Customer
        {
            Name = request.Name.Trim(),
            Phone = request.Phone.Trim(),
            Email = email,
            SessionId = hasGuestSession ? guestSessionHash : Guid.NewGuid().ToString("N")
        };

        var login = new LoginAccount
        {
            SubjectId = customer.Id,
            Email = email,
            PasswordHash = Passwords.Hash(request.Password),
            Role = UserRole.Customer,
            IsActive = true
        };

        db.Customers.Add(customer);
        db.LoginAccounts.Add(login);

        if (hasGuestSession)
        {
            var guestBookings = await db.Reservations
                .Where(r => r.CustomerSessionId == guestSessionHash && r.CustomerId == null)
                .ToListAsync();
            foreach (var booking in guestBookings)
            {
                booking.CustomerId = customer.Id;
            }
        }

        await db.SaveChangesAsync();

        var token = Tokens.Create(customer.Id.ToString(), email, UserRole.Customer, config);
        return Created($"/api/auth/customer/me", new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email,
            phone = customer.Phone,
            role = UserRole.Customer.ToString(),
            token
        });
    }

    [HttpPost("customer/login")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> CustomerLogin(CustomerLoginRequest request)
    {
        if (string.IsNullOrWhiteSpace(request?.Email) || string.IsNullOrWhiteSpace(request?.Password))
        {
            return BadRequest(new { message = "البريد الإلكتروني وكلمة المرور مطلوبة." });
        }

        var email = request.Email.Trim().ToLowerInvariant();
        var account = await db.LoginAccounts.FirstOrDefaultAsync(a =>
            a.Email.ToLower() == email &&
            a.Role == UserRole.Customer &&
            a.IsActive);

        if (account is null || !Passwords.Verify(request.Password, account.PasswordHash))
        {
            return Unauthorized(new { message = "البريد الإلكتروني أو كلمة المرور غير صحيحة." });
        }

        if (Passwords.NeedsRehash(account.PasswordHash))
        {
            account.PasswordHash = Passwords.Hash(request.Password);
        }

        var customer = await db.Customers.FirstOrDefaultAsync(c => c.Id == account.SubjectId);
        if (customer is null)
        {
            customer = new Customer
            {
                Id = account.SubjectId,
                Email = email,
                SessionId = Guid.NewGuid().ToString("N")
            };
            db.Customers.Add(customer);
        }

        if (CustomerSessions.TryGetHash(Request, out var guestSessionHash))
        {
            var guestBookings = await db.Reservations
                .Where(r => r.CustomerSessionId == guestSessionHash && r.CustomerId == null)
                .ToListAsync();
            foreach (var booking in guestBookings)
            {
                booking.CustomerId = customer.Id;
            }
        }

        await db.SaveChangesAsync();

        var token = Tokens.Create(customer.Id.ToString(), email, UserRole.Customer, config);
        return Ok(new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email ?? email,
            phone = customer.Phone,
            role = UserRole.Customer.ToString(),
            token
        });
    }

    [HttpGet("customer/me")]
    [Authorize(Roles = "Customer")]
    public async Task<IActionResult> CustomerMe()
    {
        var customerId = venueAuth.GetCallerAdminId();
        if (customerId is null) return Unauthorized();

        var customer = await db.Customers.AsNoTracking().FirstOrDefaultAsync(c => c.Id == customerId.Value);
        if (customer is null) return NotFound();

        return Ok(new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email ?? venueAuth.GetCallerEmail(),
            phone = customer.Phone,
            hasAvatar = !string.IsNullOrWhiteSpace(customer.AvatarPath),
            role = UserRole.Customer.ToString()
        });
    }

    public sealed record UpdateCustomerProfileRequest(string? Name, string? Phone);

    [HttpPut("customer/profile")]
    [Authorize(Roles = "Customer")]
    public async Task<IActionResult> UpdateCustomerProfile([FromBody] UpdateCustomerProfileRequest request, CancellationToken ct)
    {
        var customerId = venueAuth.GetCallerAdminId();
        if (customerId is null) return Unauthorized();

        var customer = await db.Customers.FirstOrDefaultAsync(c => c.Id == customerId.Value, ct);
        if (customer is null) return NotFound();

        if (!string.IsNullOrWhiteSpace(request.Name))
            customer.Name = request.Name.Trim();
        if (!string.IsNullOrWhiteSpace(request.Phone))
            customer.Phone = request.Phone.Trim();

        await db.SaveChangesAsync(ct);

        return Ok(new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email ?? venueAuth.GetCallerEmail(),
            phone = customer.Phone,
            hasAvatar = !string.IsNullOrWhiteSpace(customer.AvatarPath),
            role = UserRole.Customer.ToString()
        });
    }

    [HttpPost("customer/avatar")]
    [Authorize(Roles = "Customer")]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(ImageUploads.MaxImageSizeBytes)]
    public async Task<IActionResult> UploadCustomerAvatar([FromForm(Name = "avatar")] IFormFile? avatar, CancellationToken ct)
    {
        var customerId = venueAuth.GetCallerAdminId();
        if (customerId is null) return Unauthorized();
        if (!ImageUploads.TryValidate(avatar, out var contentType, out var extension, out var error))
            return BadRequest(new { message = error });

        var customer = await db.Customers.FirstOrDefaultAsync(c => c.Id == customerId.Value, ct);
        if (customer is null) return NotFound();

        var avatarsDir = Path.Combine(Directory.GetCurrentDirectory(), "App_Data", "avatars");
        Directory.CreateDirectory(avatarsDir);

        var fileName = $"{customer.Id:N}{extension}";
        var fullPath = Path.Combine(avatarsDir, fileName);

        await using (var fs = System.IO.File.Create(fullPath))
        {
            await avatar!.CopyToAsync(fs, ct);
        }

        customer.AvatarPath = $"{fileName}|{contentType}";
        await db.SaveChangesAsync(ct);

        return Ok(new
        {
            id = customer.Id,
            hasAvatar = true,
            avatarUrl = $"/api/auth/customer/{customer.Id}/avatar"
        });
    }

    [HttpGet("customer/{id:guid}/avatar")]
    [AllowAnonymous]
    public async Task<IActionResult> GetCustomerAvatar(Guid id, CancellationToken ct)
    {
        var customer = await db.Customers.AsNoTracking().FirstOrDefaultAsync(c => c.Id == id, ct);
        if (customer is null || string.IsNullOrWhiteSpace(customer.AvatarPath))
            return NotFound();

        var parts = customer.AvatarPath.Split('|');
        var fileName = parts[0];
        var contentType = parts.Length > 1 ? parts[1] : "image/jpeg";
        var fullPath = Path.Combine(Directory.GetCurrentDirectory(), "App_Data", "avatars", fileName);
        if (!System.IO.File.Exists(fullPath))
            return NotFound();

        return PhysicalFile(fullPath, contentType);
    }
}


