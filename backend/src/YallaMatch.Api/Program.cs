using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.ResponseCompression;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using YallaMatch.Application.Abstractions;
using YallaMatch.Infrastructure.Persistence;
using YallaMatch.Infrastructure.Realtime;
using YallaMatch.Infrastructure.Services;


var builder = WebApplication.CreateBuilder(args);

builder.Services.AddHttpContextAccessor();
builder.Services.AddMemoryCache();
builder.Services.AddControllers();
builder.Services.AddSignalR();
builder.Services.AddSingleton<INotificationService, NotificationService>();
builder.Services.AddSingleton<VideoUploadProcessor>();
builder.Services.AddSingleton<VideoUploadQueueSignal>();
builder.Services.AddScoped<IVenueAuthorizationService, VenueAuthorizationService>();
builder.Services.AddScoped<ICourtSlotLockService, CourtSlotLockService>();
builder.Services.AddHostedService<OutboxRealtimeDispatcher>();
builder.Services.AddHostedService<OpenMatchDailyHostedService>();
builder.Services.AddHostedService<VideoUploadHostedService>();

builder.Services.AddResponseCompression(options =>
{
    options.EnableForHttps = true;
    options.Providers.Add<BrotliCompressionProvider>();
    options.Providers.Add<GzipCompressionProvider>();
});
builder.Services.Configure<FormOptions>(options => options.MultipartBodyLengthLimit = 5 * 1024 * 1024);

var connectionString = builder.Configuration.GetConnectionString("DefaultConnection");
if (string.IsNullOrWhiteSpace(connectionString))
    throw new InvalidOperationException("ConnectionStrings:DefaultConnection (SQL Server) must be configured.");

builder.Services.AddDbContext<YallaMatchDbContext>(options =>
{
    options.UseSqlServer(connectionString, sql => sql.MigrationsAssembly("YallaMatch.Infrastructure"));
});

var allowedOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
if (!builder.Environment.IsDevelopment() && allowedOrigins.Length == 0)
    throw new InvalidOperationException("Cors:AllowedOrigins must be configured outside development.");

builder.Services.AddCors(options =>
{
    options.AddDefaultPolicy(policy =>
    {
        if (builder.Environment.IsDevelopment() && allowedOrigins.Length == 0)
        {
            policy.SetIsOriginAllowed(_ => true)
                .AllowAnyHeader()
                .AllowAnyMethod()
                .AllowCredentials();
            return;
        }

        policy.WithOrigins(allowedOrigins)
            .AllowAnyHeader()
            .AllowAnyMethod()
            .AllowCredentials();
    });
});

static string ClientKey(HttpContext context) => context.Connection.RemoteIpAddress?.ToString() ?? "unknown";
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    options.AddPolicy("auth", context => RateLimitPartition.GetFixedWindowLimiter(
        $"auth:{ClientKey(context)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 5, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
    options.AddPolicy("tracking", context => RateLimitPartition.GetFixedWindowLimiter(
        $"tracking:{ClientKey(context)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 20, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
    options.AddPolicy("booking", context => RateLimitPartition.GetFixedWindowLimiter(
        $"booking:{ClientKey(context)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 10, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
    options.AddPolicy("uploads", context => RateLimitPartition.GetFixedWindowLimiter(
        $"uploads:{ClientKey(context)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 10, Window = TimeSpan.FromMinutes(10), QueueLimit = 0 }));
    options.AddPolicy("customer-read", context => RateLimitPartition.GetFixedWindowLimiter(
        $"customer-read:{ClientKey(context)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 60, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
});

var jwtKey = builder.Configuration["Jwt:Key"];
if (string.IsNullOrWhiteSpace(jwtKey) || jwtKey.Length < 32)
    throw new InvalidOperationException("JWT signing key must be supplied through secure configuration.");
var signingKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey));
builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateIssuerSigningKey = true,
            ValidateLifetime = true,
            ValidIssuer = builder.Configuration["Jwt:Issuer"],
            ValidAudience = builder.Configuration["Jwt:Audience"],
            IssuerSigningKey = signingKey
        };

        // Allow SignalR WebSocket handshake authentication strictly on /hubs/schedule.
        options.Events = new JwtBearerEvents
        {
            OnMessageReceived = context =>
            {
                var accessToken = context.Request.Query["access_token"];
                if (!string.IsNullOrEmpty(accessToken) &&
                    context.HttpContext.Request.Path.StartsWithSegments("/hubs/schedule"))
                {
                    context.Token = accessToken;
                }
                return Task.CompletedTask;
            }
        };
    });
builder.Services.AddAuthorization();

var app = builder.Build();

app.UseExceptionHandler(handler => handler.Run(async ctx =>
{
    ctx.Response.StatusCode = 500;
    ctx.Response.ContentType = "application/json";
    await ctx.Response.WriteAsync("{\"error\":\"Internal Server Error\"}");
}));

if (!app.Environment.IsDevelopment())
{
    app.UseHsts();
    app.UseHttpsRedirection();
}

app.Use(async (context, next) =>
{
    context.Response.Headers.Append("X-Content-Type-Options", "nosniff");
    context.Response.Headers.Append("X-Frame-Options", "DENY");
    context.Response.Headers.Append("Referrer-Policy", "strict-origin-when-cross-origin");
    context.Response.Headers.Append("Permissions-Policy", "camera=(self), geolocation=(), microphone=()");
    await next();
});

app.UseResponseCompression();
app.UseRouting();
app.UseCors();
app.UseWhen(
    context => context.Request.Path.StartsWithSegments("/payment-screenshots"),
    branch => branch.Run(context =>
    {
        context.Response.StatusCode = StatusCodes.Status404NotFound;
        return Task.CompletedTask;
    }));
app.UseStaticFiles();
app.UseAuthentication();
app.UseRateLimiter();
app.UseAuthorization();
app.MapGet("/health", () => Results.Ok(new { status = "ok", provider = "SqlServer", runtime = ".NET 10" }));
app.MapControllers();
app.MapHub<ScheduleHub>("/hubs/schedule");

using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<YallaMatchDbContext>();
    if (db.Database.IsRelational())
    {
        var pending = await db.Database.GetPendingMigrationsAsync();
        if (pending.Any())
        {
            await db.Database.MigrateAsync();
        }
        await db.Database.ExecuteSqlRawAsync(@"
            IF COL_LENGTH('dbo.Customers', 'Gender') IS NULL
                ALTER TABLE [dbo].[Customers] ADD [Gender] NVARCHAR(16) NULL;
            IF COL_LENGTH('dbo.OpenMatches', 'IsLadiesOnly') IS NULL
                ALTER TABLE [dbo].[OpenMatches] ADD [IsLadiesOnly] BIT NOT NULL CONSTRAINT [DF_OpenMatches_IsLadiesOnly] DEFAULT (0);
            IF COL_LENGTH('dbo.OpenMatchTemplates', 'IsLadiesOnly') IS NULL
                ALTER TABLE [dbo].[OpenMatchTemplates] ADD [IsLadiesOnly] BIT NOT NULL CONSTRAINT [DF_OpenMatchTemplates_IsLadiesOnly] DEFAULT (0);
        ");
    }
    await DbSeeder.SeedAsync(db, app.Environment.IsDevelopment());
}

app.Run();

