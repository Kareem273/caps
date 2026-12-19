using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata;
using Microsoft.EntityFrameworkCore.Storage.ValueConversion;
using YallaMatch.Domain.Entities;
using YallaMatch.Domain.Enums;
using YallaMatch.Domain.Legacy;

namespace YallaMatch.Infrastructure.Persistence;

public sealed class YallaMatchDbContext(DbContextOptions<YallaMatchDbContext> options) : DbContext(options)
{
    // YallaMatch Core DbSets
    public DbSet<Admin> Admins => Set<Admin>();
    public DbSet<LoginAccount> LoginAccounts => Set<LoginAccount>();
    public DbSet<Venue> Venues => Set<Venue>();
    public DbSet<VenueMembership> VenueMemberships => Set<VenueMembership>();
    public DbSet<Court> Courts => Set<Court>();
    public DbSet<CourtSlotBlock> CourtSlotBlocks => Set<CourtSlotBlock>();
    public DbSet<CourtSlotUnit> CourtSlotUnits => Set<CourtSlotUnit>();
    public DbSet<CourtScheduleVersion> CourtScheduleVersions => Set<CourtScheduleVersion>();
    public DbSet<Customer> Customers => Set<Customer>();
    public DbSet<Reservation> Reservations => Set<Reservation>();
    public DbSet<PaymentConfirmation> PaymentConfirmations => Set<PaymentConfirmation>();
    public DbSet<RefundRecord> RefundRecords => Set<RefundRecord>();
    public DbSet<FriendlyTournament> FriendlyTournaments => Set<FriendlyTournament>();
    public DbSet<TournamentTeam> TournamentTeams => Set<TournamentTeam>();
    public DbSet<TournamentMatch> TournamentMatches => Set<TournamentMatch>();
    public DbSet<OpenMatch> OpenMatches => Set<OpenMatch>();
    public DbSet<OpenMatchPlayer> OpenMatchPlayers => Set<OpenMatchPlayer>();
    public DbSet<OpenMatchTemplate> OpenMatchTemplates => Set<OpenMatchTemplate>();
    public DbSet<RefereeProfile> RefereeProfiles => Set<RefereeProfile>();
    public DbSet<MatchRecord> MatchRecords => Set<MatchRecord>();
    public DbSet<MatchPlayerStat> MatchPlayerStats => Set<MatchPlayerStat>();
    public DbSet<MatchVideo> MatchVideos => Set<MatchVideo>();
    public DbSet<VideoUploadJob> VideoUploadJobs => Set<VideoUploadJob>();
    public DbSet<AppNotification> AppNotifications => Set<AppNotification>();
    public DbSet<AuditLog> AuditLogs => Set<AuditLog>();
    public DbSet<OutboxMessage> OutboxMessages => Set<OutboxMessage>();

    // School System & RMS Core DbSets
    public DbSet<AccountEntity> Accounts => Set<AccountEntity>();
    public DbSet<StudentExtension> StudentExtensions => Set<StudentExtension>();
    public DbSet<GradeEntity> Grades => Set<GradeEntity>();
    public DbSet<ClassEntity> Classes => Set<ClassEntity>();
    public DbSet<ProjectEntity> Projects => Set<ProjectEntity>();
    public DbSet<Employee> Employees => Set<Employee>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Admin>().HasIndex(a => a.Email).IsUnique();
        modelBuilder.Entity<LoginAccount>().HasIndex(a => a.Email).IsUnique();
        modelBuilder.Entity<LoginAccount>().HasIndex(a => new { a.SubjectId, a.Role }).IsUnique();
        modelBuilder.Entity<Customer>().HasIndex(c => c.Email).IsUnique().HasFilter("[Email] IS NOT NULL");
        modelBuilder.Entity<AccountEntity>().HasIndex(a => a.Email).IsUnique();

        modelBuilder.Entity<Court>()
            .HasOne(c => c.ManagerAccount)
            .WithMany()
            .HasForeignKey(c => c.ManagerAccountId)
            .OnDelete(DeleteBehavior.SetNull);

        modelBuilder.Entity<Reservation>()
            .HasOne(r => r.Court)
            .WithMany(c => c.Reservations)
            .HasForeignKey(r => r.CourtId)
            .OnDelete(DeleteBehavior.Restrict);

        modelBuilder.Entity<Reservation>()
            .HasOne(r => r.Customer)
            .WithMany(c => c.Reservations)
            .HasForeignKey(r => r.CustomerId)
            .OnDelete(DeleteBehavior.SetNull);

        modelBuilder.Entity<CourtSlotBlock>()
            .HasOne(s => s.Court)
            .WithMany(c => c.SlotBlocks)
            .HasForeignKey(s => s.CourtId)
            .OnDelete(DeleteBehavior.Cascade);

        modelBuilder.Entity<Reservation>().Property(r => r.CustomerSessionId).HasMaxLength(64);
        modelBuilder.Entity<Reservation>().Property(r => r.TrackingCode).HasMaxLength(40);
        modelBuilder.Entity<Reservation>().HasIndex(r => new { r.CustomerSessionId, r.CreatedAtUtc });
        modelBuilder.Entity<Reservation>().HasIndex(r => new { r.CourtId, r.Date, r.FromHour, r.ToHour });
        modelBuilder.Entity<Reservation>().HasIndex(r => new { r.PaymentStatus, r.CreatedAtUtc });
        modelBuilder.Entity<Reservation>().HasIndex(r => r.QrToken).IsUnique().HasFilter("[QrToken] IS NOT NULL");
        modelBuilder.Entity<Reservation>().HasIndex(r => r.TrackingCode).IsUnique().HasFilter("[TrackingCode] IS NOT NULL");
        modelBuilder.Entity<CourtSlotBlock>().HasIndex(s => new { s.CourtId, s.Date, s.FromHour, s.ToHour }).IsUnique();
        modelBuilder.Entity<Court>().HasIndex(c => new { c.IsActive, c.SportType, c.Name });
        modelBuilder.Entity<AuditLog>().HasIndex(log => log.Timestamp);

        modelBuilder.Entity<PaymentConfirmation>()
            .HasOne(p => p.Reservation)
            .WithOne(r => r.PaymentConfirmation)
            .HasForeignKey<PaymentConfirmation>(p => p.ReservationId)
            .OnDelete(DeleteBehavior.Cascade);

        modelBuilder.Entity<RefundRecord>()
            .HasOne(r => r.Reservation)
            .WithOne(r => r.Refund)
            .HasForeignKey<RefundRecord>(r => r.ReservationId)
            .OnDelete(DeleteBehavior.Cascade);

        modelBuilder.Entity<Court>().Property(c => c.Price).HasPrecision(18, 2);
        modelBuilder.Entity<Court>()
            .Property(c => c.SportType)
            .HasConversion(
                v => v.ToString(),
                v => ParseCourtSportType(v))
            .HasMaxLength(32)
            .HasDefaultValue(CourtSportType.Football);
        modelBuilder.Entity<Reservation>().Property(r => r.Price).HasPrecision(18, 2);
        modelBuilder.Entity<RefundRecord>().Property(r => r.Amount).HasPrecision(18, 2);

        // Multi-Owner Venues & Venue Staff RBAC
        modelBuilder.Entity<Venue>(v =>
        {
            v.Property(x => x.Name).HasMaxLength(160).IsRequired();
            v.Property(x => x.Place).HasMaxLength(200);
            v.Property(x => x.TimeZoneId).HasMaxLength(64).IsRequired();
            v.HasIndex(x => x.OwnerAdminId);
            v.HasOne(x => x.OwnerAdmin)
                .WithMany()
                .HasForeignKey(x => x.OwnerAdminId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<VenueMembership>(m =>
        {
            m.Property(x => x.Role).HasConversion<string>().HasMaxLength(32);
            m.HasIndex(x => new { x.VenueId, x.AdminId }).IsUnique();
            m.HasIndex(x => new { x.AdminId, x.IsActive });
            m.HasOne(x => x.Venue)
                .WithMany(v => v.Memberships)
                .HasForeignKey(x => x.VenueId)
                .OnDelete(DeleteBehavior.Cascade);
            m.HasOne(x => x.Admin)
                .WithMany()
                .HasForeignKey(x => x.AdminId)
                .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<Court>()
            .HasOne(c => c.Venue)
            .WithMany(v => v.Courts)
            .HasForeignKey(c => c.VenueId)
            .OnDelete(DeleteBehavior.SetNull);

        modelBuilder.Entity<Court>().HasIndex(c => new { c.VenueId, c.IsActive });
        modelBuilder.Entity<Reservation>().HasIndex(r => new { r.VenueId, r.Status, r.Date });
        modelBuilder.Entity<AuditLog>().HasIndex(l => new { l.VenueId, l.Timestamp });

        // Fixed 1-hour slot locking table (PK prevents concurrent overlaps without Serializable deadlocks)
        modelBuilder.Entity<CourtSlotUnit>(u =>
        {
            u.HasKey(x => new { x.CourtId, x.Date, x.Hour });
            u.Property(x => x.Date).HasMaxLength(10);
            u.Property(x => x.AllocationType).HasMaxLength(32).IsRequired();
            u.HasIndex(x => x.OwnerId);
        });

        modelBuilder.Entity<CourtScheduleVersion>(v =>
        {
            v.HasKey(x => new { x.CourtId, x.Date });
            v.Property(x => x.Date).HasMaxLength(10);
        });

        modelBuilder.Entity<OutboxMessage>(o =>
        {
            o.HasKey(x => x.Id);
            o.Property(x => x.EventType).HasMaxLength(80).IsRequired();
            o.Property(x => x.GroupKey).HasMaxLength(120).IsRequired();
            o.HasIndex(x => new { x.ProcessedAtUtc, x.Id });
        });

        modelBuilder.Entity<FriendlyTournament>(t =>
        {
            t.Property(x => x.Title).HasMaxLength(160).IsRequired();
            t.Property(x => x.Format).HasMaxLength(80).IsRequired();
            t.Property(x => x.Level).HasMaxLength(64).IsRequired();
            t.Property(x => x.MatchDays).HasMaxLength(120).IsRequired();
            t.Property(x => x.SchedulingMode).HasMaxLength(32).IsRequired();
            t.Property(x => x.CancellationReason).HasMaxLength(240);
            t.Property(x => x.Date).HasMaxLength(10).IsRequired();
            t.Property(x => x.EndDate).HasMaxLength(10).IsRequired();
            t.Property(x => x.OrganizerSessionId).HasMaxLength(64);
            t.Property(x => x.CourtBookingPrice).HasPrecision(18, 2);
            t.Property(x => x.TeamShareAmount).HasPrecision(18, 2);
            t.Property(x => x.ActivationFeeAmount).HasPrecision(18, 2);
            t.Property(x => x.ActivationRejectionReason).HasMaxLength(240);
            t.Property(x => x.SportType)
                .HasConversion(v => v.ToString(), v => ParseCourtSportType(v))
                .HasMaxLength(32);
            t.HasOne(x => x.Court)
                .WithMany()
                .HasForeignKey(x => x.CourtId)
                .OnDelete(DeleteBehavior.Restrict);
            t.HasIndex(x => new { x.SportType, x.Status, x.Date });
        });

        modelBuilder.Entity<TournamentTeam>(tt =>
        {
            tt.Property(x => x.TeamName).HasMaxLength(120).IsRequired();
            tt.Property(x => x.CustomerSessionId).HasMaxLength(64);
            tt.Property(x => x.TrackingCode).HasMaxLength(40);
            tt.Property(x => x.AmountDue).HasPrecision(18, 2);
            tt.HasOne(x => x.Tournament)
                .WithMany(t => t.Teams)
                .HasForeignKey(x => x.TournamentId)
                .OnDelete(DeleteBehavior.Cascade);
            tt.HasOne(x => x.Customer)
                .WithMany()
                .HasForeignKey(x => x.CustomerId)
                .OnDelete(DeleteBehavior.SetNull);
            tt.HasIndex(x => new { x.TournamentId, x.Status });
            tt.HasIndex(x => new { x.CustomerSessionId, x.JoinedAtUtc });
            tt.HasIndex(x => x.QrToken).IsUnique().HasFilter("[QrToken] IS NOT NULL");
            tt.HasIndex(x => x.TrackingCode).IsUnique().HasFilter("[TrackingCode] IS NOT NULL");
        });

        modelBuilder.Entity<TournamentMatch>(tm =>
        {
            tm.Property(x => x.MatchLabel).HasMaxLength(80).IsRequired();
            tm.Property(x => x.HomeTeamName).HasMaxLength(120).IsRequired();
            tm.Property(x => x.AwayTeamName).HasMaxLength(120).IsRequired();
            tm.Property(x => x.Date).HasMaxLength(10).IsRequired();
            tm.HasOne(x => x.Tournament)
                .WithMany(t => t.Matches)
                .HasForeignKey(x => x.TournamentId)
                .OnDelete(DeleteBehavior.Cascade);
            tm.HasIndex(x => new { x.TournamentId, x.RoundNumber });
        });

        modelBuilder.Entity<OpenMatch>(om =>
        {
            om.Property(x => x.Title).HasMaxLength(160).IsRequired();
            om.Property(x => x.Date).HasMaxLength(10).IsRequired();
            om.Property(x => x.HostSessionId).HasMaxLength(64);
            om.Property(x => x.CancellationReason).HasMaxLength(240);
            om.Property(x => x.CourtBookingPrice).HasPrecision(18, 2);
            om.Property(x => x.PerPlayerPrice).HasPrecision(18, 2);
            om.Property(x => x.Version).IsConcurrencyToken();
            om.Property(x => x.SportType)
                .HasConversion(v => v.ToString(), v => ParseCourtSportType(v))
                .HasMaxLength(32);
            om.HasOne(x => x.Court)
                .WithMany()
                .HasForeignKey(x => x.CourtId)
                .OnDelete(DeleteBehavior.Restrict);
            om.HasIndex(x => new { x.SportType, x.Status, x.Date });
            om.HasIndex(x => new { x.CourtId, x.Date, x.TemplateId, x.FromHour }).IsUnique().HasFilter("[TemplateId] IS NOT NULL");
        });

        modelBuilder.Entity<OpenMatchPlayer>(omp =>
        {
            omp.Property(x => x.PlayerName).HasMaxLength(120).IsRequired();
            omp.Property(x => x.CustomerSessionId).HasMaxLength(64);
            omp.Property(x => x.TrackingCode).HasMaxLength(40);
            omp.Property(x => x.AssignedTeam).HasMaxLength(16).IsRequired();
            omp.Property(x => x.AmountDue).HasPrecision(18, 2);
            omp.HasOne(x => x.OpenMatch)
                .WithMany(m => m.Players)
                .HasForeignKey(x => x.OpenMatchId)
                .OnDelete(DeleteBehavior.Cascade);
            omp.HasOne(x => x.Customer)
                .WithMany()
                .HasForeignKey(x => x.CustomerId)
                .OnDelete(DeleteBehavior.SetNull);
            omp.HasIndex(x => new { x.OpenMatchId, x.IsWithdrawn });
            omp.HasIndex(x => new { x.CustomerSessionId, x.JoinedAtUtc });
            omp.HasIndex(x => x.QrToken).IsUnique().HasFilter("[QrToken] IS NOT NULL");
            omp.HasIndex(x => x.TrackingCode).IsUnique().HasFilter("[TrackingCode] IS NOT NULL");
        });

        modelBuilder.Entity<OpenMatchTemplate>(t =>
        {
            t.Property(x => x.PerPlayerPrice).HasPrecision(18, 2);
            t.Property(x => x.DaysOfWeekCsv).HasMaxLength(120);
            t.HasOne(x => x.Court).WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Cascade);
            t.HasIndex(x => x.CourtId).IsUnique();
            t.HasIndex(x => x.IsEnabled);
        });

        modelBuilder.Entity<RefereeProfile>(r =>
        {
            r.Property(x => x.FullName).HasMaxLength(140).IsRequired();
            r.Property(x => x.Email).HasMaxLength(180).IsRequired();
            r.Property(x => x.Area).HasMaxLength(120).IsRequired();
            r.HasIndex(x => x.SubjectId).IsUnique();
            r.HasIndex(x => new { x.Area, x.IsActive });
        });

        modelBuilder.Entity<MatchRecord>(m =>
        {
            m.Property(x => x.Area).HasMaxLength(120).IsRequired();
            m.Property(x => x.Date).HasMaxLength(10).IsRequired();
            m.Property(x => x.WinningTeam).HasMaxLength(16);
            m.Property(x => x.Status).HasConversion<string>().HasMaxLength(24);
            m.HasOne(x => x.Court).WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Restrict);
            m.HasMany(x => x.Players).WithOne(p => p.Match).HasForeignKey(p => p.MatchId).OnDelete(DeleteBehavior.Cascade);
            m.HasOne(x => x.Video).WithOne(v => v.Match).HasForeignKey<MatchVideo>(v => v.MatchId).OnDelete(DeleteBehavior.Cascade);
            m.HasIndex(x => new { x.RefereeUserId, x.Date });
            m.HasIndex(x => x.ReservationId).IsUnique().HasFilter("[ReservationId] IS NOT NULL");
            m.HasIndex(x => x.OpenMatchId).IsUnique().HasFilter("[OpenMatchId] IS NOT NULL");
        });

        modelBuilder.Entity<MatchPlayerStat>(p =>
        {
            p.Property(x => x.GuestName).HasMaxLength(140);
            p.Property(x => x.Team).HasMaxLength(16).IsRequired();
            p.HasIndex(x => x.CustomerId);
            p.HasIndex(x => new { x.MatchId, x.CustomerId });
        });

        modelBuilder.Entity<MatchVideo>(v =>
        {
            v.Property(x => x.YoutubeUrl).HasMaxLength(500).IsRequired();
            v.Property(x => x.Title).HasMaxLength(200).IsRequired();
            v.HasIndex(x => x.MatchId).IsUnique();
        });

        modelBuilder.Entity<VideoUploadJob>(j =>
        {
            j.Property(x => x.SourceType).HasMaxLength(32).IsRequired();
            j.Property(x => x.Status).HasConversion<string>().HasMaxLength(24);
            j.Property(x => x.LocalFilePath).HasMaxLength(400).IsRequired();
            j.Property(x => x.Title).HasMaxLength(200).IsRequired();
            j.Property(x => x.YoutubeUrl).HasMaxLength(500);
            j.Property(x => x.ErrorMessage).HasMaxLength(500);
            j.HasIndex(x => new { x.Status, x.CreatedAtUtc });
        });

        modelBuilder.Entity<AppNotification>(n =>
        {
            n.Property(x => x.RecipientSessionId).HasMaxLength(64);
            n.Property(x => x.Type).HasMaxLength(48).IsRequired();
            n.Property(x => x.Title).HasMaxLength(200).IsRequired();
            n.Property(x => x.Body).HasMaxLength(500).IsRequired();
            n.Property(x => x.ReferenceId).HasMaxLength(64);
            n.HasIndex(x => new { x.RecipientUserId, x.IsRead, x.CreatedAtUtc });
            n.HasIndex(x => new { x.RecipientSessionId, x.IsRead, x.CreatedAtUtc });
        });

        foreach (var entityType in modelBuilder.Model.GetEntityTypes())
        {
            var idProp = entityType.FindProperty("Id");
            if (idProp is not null && idProp.ClrType == typeof(Guid))
            {
                idProp.ValueGenerated = ValueGenerated.Never;
            }
        }
    }

    private static CourtSportType ParseCourtSportType(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return CourtSportType.Football;
        if (Enum.TryParse<CourtSportType>(value, ignoreCase: true, out var parsed)) return parsed;
        return value.Trim().ToLowerInvariant() switch
        {
            "soccer" => CourtSportType.Football,
            "basketball" => CourtSportType.Handball,
            "multi" or "multi-purpose" => CourtSportType.Multipurpose,
            "tabletennis" or "table tennis" or "tennis table" => CourtSportType.Padel,
            _ => CourtSportType.Football
        };
    }
}

