using System.Net;
using System.Net.Mail;
using System.Security.Cryptography;
using System.Text.Json;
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
        var verificationCode = RandomNumberGenerator.GetInt32(100000, 999999).ToString();
        var customer = new Customer
        {
            Name = request.Name.Trim(),
            Phone = request.Phone.Trim(),
            Email = email,
            Gender = NormalizeGender(request.Gender),
            IsEmailVerified = false,
            EmailVerificationCode = verificationCode,
            EmailVerificationExpiresAtUtc = DateTimeOffset.UtcNow.AddMinutes(15),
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

        var sentViaSmtp = await TrySendVerificationEmailAsync(email, customer.Name ?? "Player", verificationCode);

        var token = Tokens.Create(customer.Id.ToString(), email, UserRole.Customer, config);
        return Created($"/api/auth/customer/me", new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email,
            phone = customer.Phone,
            gender = customer.Gender,
            isEmailVerified = customer.IsEmailVerified,
            requiresEmailVerification = true,
            verificationCodePreview = sentViaSmtp ? null : verificationCode,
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
            gender = customer.Gender,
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
            gender = customer.Gender,
            hasAvatar = !string.IsNullOrWhiteSpace(customer.AvatarPath),
            role = UserRole.Customer.ToString()
        });
    }

    public sealed record UpdateCustomerProfileRequest(string? Name, string? Phone, string? Gender = null);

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
        var normalizedGender = NormalizeGender(request.Gender);
        if (normalizedGender is not null)
            customer.Gender = normalizedGender;

        await db.SaveChangesAsync(ct);

        return Ok(new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email ?? venueAuth.GetCallerEmail(),
            phone = customer.Phone,
            gender = customer.Gender,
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

    public sealed record VerifyEmailRequest(string Email, string Code);
    public sealed record ResendVerificationRequest(string Email);
    public sealed record GoogleLoginRequest(string? IdToken = null, string? AccessToken = null);

    [HttpPost("customer/verify-email")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> VerifyCustomerEmail([FromBody] VerifyEmailRequest request, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(request.Email) || string.IsNullOrWhiteSpace(request.Code))
            return BadRequest(new { message = "البريد الإلكتروني وكود التحقق مطلوبان." });

        var email = request.Email.Trim().ToLowerInvariant();
        var customer = await db.Customers.FirstOrDefaultAsync(c => c.Email != null && c.Email.ToLower() == email, ct);
        if (customer is null)
            return NotFound(new { message = "الحساب غير موجود." });

        if (customer.IsEmailVerified)
            return Ok(new { verified = true });

        if (!string.Equals(customer.EmailVerificationCode, request.Code.Trim(), StringComparison.Ordinal) ||
            customer.EmailVerificationExpiresAtUtc is null ||
            customer.EmailVerificationExpiresAtUtc < DateTimeOffset.UtcNow)
        {
            return BadRequest(new { message = "كود التحقق غير صحيح أو منتهي الصلاحية." });
        }

        customer.IsEmailVerified = true;
        customer.EmailVerificationCode = null;
        customer.EmailVerificationExpiresAtUtc = null;
        await db.SaveChangesAsync(ct);

        return Ok(new { verified = true });
    }

    [HttpPost("customer/resend-verification")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> ResendVerification([FromBody] ResendVerificationRequest request, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(request.Email))
            return BadRequest(new { message = "البريد الإلكتروني مطلوب." });

        var email = request.Email.Trim().ToLowerInvariant();
        var customer = await db.Customers.FirstOrDefaultAsync(c => c.Email != null && c.Email.ToLower() == email, ct);
        if (customer is null)
            return NotFound(new { message = "الحساب غير موجود." });

        var code = RandomNumberGenerator.GetInt32(100000, 999999).ToString();
        customer.EmailVerificationCode = code;
        customer.EmailVerificationExpiresAtUtc = DateTimeOffset.UtcNow.AddMinutes(15);
        await db.SaveChangesAsync(ct);

        var sent = await TrySendVerificationEmailAsync(email, customer.Name ?? "Player", code);
        return Ok(new { sent = true, verificationCodePreview = sent ? null : code });
    }

    [HttpPost("customer/google")]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> GoogleCustomerLogin([FromBody] GoogleLoginRequest request, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(request.IdToken) && string.IsNullOrWhiteSpace(request.AccessToken))
            return BadRequest(new { message = "Google token is required." });

        using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        HttpResponseMessage resp;
        if (!string.IsNullOrWhiteSpace(request.IdToken))
        {
            resp = await http.GetAsync(
                $"https://oauth2.googleapis.com/tokeninfo?id_token={Uri.EscapeDataString(request.IdToken.Trim())}", ct);
        }
        else
        {
            using var reqMsg = new HttpRequestMessage(HttpMethod.Get, "https://www.googleapis.com/oauth2/v3/userinfo");
            reqMsg.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", request.AccessToken!.Trim());
            resp = await http.SendAsync(reqMsg, ct);
        }

        if (!resp.IsSuccessStatusCode)
            return Unauthorized(new { message = "تعذر التحقق من حساب جوجل." });

        using var doc = JsonDocument.Parse(await resp.Content.ReadAsStringAsync(ct));
        var root = doc.RootElement;
        var email = root.TryGetProperty("email", out var em) ? em.GetString()?.Trim().ToLowerInvariant() : null;
        var name = root.TryGetProperty("name", out var nm) ? nm.GetString()?.Trim() : null;
        var sub = root.TryGetProperty("sub", out var sb) ? sb.GetString()?.Trim() : null;
        var emailVerified = root.TryGetProperty("email_verified", out var ev) &&
                            (ev.ValueKind == JsonValueKind.True ||
                             (ev.ValueKind == JsonValueKind.String && string.Equals(ev.GetString(), "true", StringComparison.OrdinalIgnoreCase)));

        if (string.IsNullOrWhiteSpace(email) || !emailVerified)
            return Unauthorized(new { message = "يجب أن يكون بريد جوجل مفعلاً." });

        var hasGuestSession = CustomerSessions.TryGetHash(Request, out var guestSessionHash);
        var customer = await db.Customers.FirstOrDefaultAsync(c => c.Email != null && c.Email.ToLower() == email, ct);
        if (customer is null)
        {
            customer = new Customer
            {
                Name = string.IsNullOrWhiteSpace(name) ? email.Split('@')[0] : name,
                Email = email,
                IsEmailVerified = true,
                GoogleSubjectId = sub,
                SessionId = hasGuestSession ? guestSessionHash : Guid.NewGuid().ToString("N")
            };
            db.Customers.Add(customer);
            db.LoginAccounts.Add(new LoginAccount
            {
                SubjectId = customer.Id,
                Email = email,
                PasswordHash = Passwords.Hash(Guid.NewGuid().ToString("N")),
                Role = UserRole.Customer,
                IsActive = true
            });
        }
        else
        {
            customer.IsEmailVerified = true;
            if (!string.IsNullOrWhiteSpace(sub)) customer.GoogleSubjectId = sub;
            if (string.IsNullOrWhiteSpace(customer.Name) && !string.IsNullOrWhiteSpace(name)) customer.Name = name;
        }

        if (hasGuestSession)
        {
            var guestBookings = await db.Reservations
                .Where(r => r.CustomerSessionId == guestSessionHash && r.CustomerId == null)
                .ToListAsync(ct);
            foreach (var booking in guestBookings)
                booking.CustomerId = customer.Id;
        }

        await db.SaveChangesAsync(ct);

        var token = Tokens.Create(customer.Id.ToString(), email, UserRole.Customer, config);
        return Ok(new
        {
            id = customer.Id,
            name = customer.Name,
            email = customer.Email ?? email,
            phone = customer.Phone,
            gender = customer.Gender,
            isEmailVerified = true,
            role = UserRole.Customer.ToString(),
            token
        });
    }

    private static string? NormalizeGender(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return null;
        var val = raw.Trim().ToLowerInvariant();
        if (val is "female" or "f" or "woman" or "girl" or "أنثى" or "بنات") return "Female";
        if (val is "male" or "m" or "man" or "boy" or "ذكر" or "ولاد") return "Male";
        return null;
    }

    private async Task<bool> TrySendVerificationEmailAsync(string toEmail, string name, string code)
    {
        var host = config["Smtp:Host"];
        if (string.IsNullOrWhiteSpace(host))
        {
            logger.LogInformation("Email verification code for {Email}: {Code} (SMTP not configured)", toEmail, code);
            return false;
        }

        try
        {
            var port = int.TryParse(config["Smtp:Port"], out var p) ? p : 587;
            var user = config["Smtp:User"];
            var pass = config["Smtp:Pass"];
            var from = config["Smtp:From"] ?? user ?? "noreply@yallamatch.local";

            using var client = new SmtpClient(host, port)
            {
                EnableSsl = true,
                Credentials = string.IsNullOrWhiteSpace(user) ? CredentialCache.DefaultNetworkCredentials : new NetworkCredential(user, pass)
            };
            using var msg = new MailMessage(from, toEmail)
            {
                Subject = "Yalla Match — Email Verification Code",
                Body = $"Hi {name},\n\nYour Yalla Match verification code is: {code}\n\nThis code expires in 15 minutes."
            };
            await client.SendMailAsync(msg);
            return true;
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "Failed to send verification email to {Email}", toEmail);
            return false;
        }
    }
}


