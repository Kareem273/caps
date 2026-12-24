import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  BarChart3,
  Bell,
  CalendarClock,
  CalendarDays,
  FileSpreadsheet,
  Moon,
  Play,
  Plus,
  RefreshCw,
  Send,
  ShieldCheck,
  Sun,
  Trophy,
  Upload,
  Users,
  Video,
} from 'lucide-react';
import { CompanyNavigation, type CompanyTab } from './components/CompanyNavigation';
import { GlassModal } from './components/GlassModal';
import { YallaMatchLogo } from './components/yalla-logo';
import { clearCompanyApiCache, clearSession, companyGet, companyLogin, companySend, getRole, getToken } from './lib/company-api';
import { exportExcelSheet, exportExcelWorkbook } from './lib/excel-export';

type Tab = CompanyTab;

const NAV_ITEMS: Array<{ id: Tab; label: string; icon: React.ComponentType<{ className?: string }>; adminOnly?: boolean }> = [
  { id: 'analytics', label: 'Analytics', icon: BarChart3 },
  { id: 'courts', label: 'All Courts', icon: CalendarDays },
  { id: 'videos', label: 'Videos & YouTube', icon: Video },
  { id: 'tournaments', label: 'Tournaments', icon: Trophy },
  { id: 'notifications', label: 'Notifications', icon: Bell },
  { id: 'templates', label: 'Open Matches', icon: CalendarClock, adminOnly: true },
  { id: 'referees', label: 'Referees', icon: ShieldCheck, adminOnly: true },
  { id: 'staff', label: 'Staff', icon: Users, adminOnly: true },
];

const SPARKLINE_PATHS = [
  'M2 18 C 12 18, 16 10, 26 12 C 35 14, 41 6, 51 8 C 56 9, 60 5, 62 3',
  'M2 16 C 10 11, 18 17, 28 13 C 38 9, 44 13, 52 7 C 57 4, 60 6, 62 3',
  'M2 19 C 11 19, 19 14, 27 16 C 36 18, 43 9, 53 10 C 58 10, 60 6, 62 4',
  'M2 15 C 12 17, 19 8, 29 11 C 39 14, 46 6, 54 8 C 58 9, 60 5, 62 3',
];

function KpiSparkline({ seed }: { seed: string }) {
  const idx = Array.from(seed).reduce((acc, ch) => acc + ch.charCodeAt(0), 0) % SPARKLINE_PATHS.length;
  return (
    <svg
      width="58"
      height="22"
      viewBox="0 0 64 22"
      fill="none"
      className="shrink-0 opacity-90 drop-shadow-[0_0_6px_rgba(34,197,94,0.35)]"
      aria-hidden="true"
    >
      <path d={SPARKLINE_PATHS[idx]} stroke="#22c55e" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

export const App: React.FC = () => {
  const [dark, setDark] = useState<boolean>(() => {
    const saved = localStorage.getItem('ym-company-theme') || localStorage.getItem('yalla-theme');
    return saved ? saved === 'dark' : true;
  });
  const [token, setToken] = useState<string | null>(() => getToken());
  const [role, setRole] = useState<string>(() => getRole());
  const [email, setEmail] = useState('superadmin@yallamatch.local');
  const [password, setPassword] = useState('Admin@12345');
  const [loginError, setLoginError] = useState('');
  const [loggingIn, setLoggingIn] = useState(false);

  const [tab, setTab] = useState<Tab>('analytics');
  const [overview, setOverview] = useState<Record<string, number> | null>(null);
  const [analytics, setAnalytics] = useState<any>(null);
  const [jobs, setJobs] = useState<any[]>([]);
  const [tournaments, setTournaments] = useState<any[]>([]);
  const [courts, setCourts] = useState<any[]>([]);
  const [templates, setTemplates] = useState<any[]>([]);
  const [openMatches, setOpenMatches] = useState<any[]>([]);
  const [selectedOpenMatch, setSelectedOpenMatch] = useState<any | null>(null);
  const [selectedCourt, setSelectedCourt] = useState<any | null>(null);
  const [selectedJob, setSelectedJob] = useState<any | null>(null);
  const [selectedTournament, setSelectedTournament] = useState<any | null>(null);
  const [selectedReferee, setSelectedReferee] = useState<any | null>(null);
  const [selectedNotification, setSelectedNotification] = useState<any | null>(null);
  const [selectedPlayerProfile, setSelectedPlayerProfile] = useState<any | null>(null);
  const [selectedKpi, setSelectedKpi] = useState<'courts' | 'hours' | 'revenue' | 'openMatches' | null>(null);
  const [referees, setReferees] = useState<any[]>([]);
  const [staff, setStaff] = useState<any[]>([]);
  const [recentNotifications, setRecentNotifications] = useState<any[]>([]);
  const [notifTitle, setNotifTitle] = useState('');
  const [notifBody, setNotifBody] = useState('');
  const [notifTarget, setNotifTarget] = useState<'Customer' | 'Referee' | 'All'>('Customer');
  const [notice, setNotice] = useState<string | null>(null);

  const [matchId, setMatchId] = useState('');
  const [videoTitle, setVideoTitle] = useState('');
  const [videoFile, setVideoFile] = useState<File | null>(null);

  const [tCourtId, setTCourtId] = useState('');
  const [tTitle, setTTitle] = useState('');
  const [tFormat, setTFormat] = useState('League (Round Robin)');
  const [tDate, setTDate] = useState('2026-12-28');
  const [tMaxTeams, setTMaxTeams] = useState(8);
  const [tFee, setTFee] = useState(200);

  const [refName, setRefName] = useState('');
  const [refEmail, setRefEmail] = useState('');
  const [refArea, setRefArea] = useState('Maadi');

  const [staffName, setStaffName] = useState('');
  const [staffEmail, setStaffEmail] = useState('');

  const [tplCourtId, setTplCourtId] = useState('');
  const [tplFromHour, setTplFromHour] = useState(20);
  const [tplToHour, setTplToHour] = useState(21);
  const [tplMaxPlayers, setTplMaxPlayers] = useState(10);
  const [tplIsRecorded, setTplIsRecorded] = useState(false);
  const [tplLadiesOnly, setTplLadiesOnly] = useState(false);
  const [tplDays, setTplDays] = useState<string[]>(['0', '1', '2', '3', '4', '5', '6']);
  const [tplPrice, setTplPrice] = useState(65);

  useEffect(() => {
    document.documentElement.classList.toggle('dark', dark);
    localStorage.setItem('ym-company-theme', dark ? 'dark' : 'light');
  }, [dark]);

  const loadData = async (forceRefresh = false) => {
    if (!getToken()) return;
    if (forceRefresh) clearCompanyApiCache();
    setNotice(null);
    const isSuperAdmin = getRole() === 'SuperAdmin';
    const opts = forceRefresh ? { fresh: true } : undefined;
    const [
      overviewRes,
      analyticsRes,
      jobsRes,
      tournamentsRes,
      courtsRes,
      notifRes,
      refereesRes,
      staffRes,
      openMatchesRes,
    ] = await Promise.allSettled([
      companyGet<Record<string, number>>('/company-dashboard/overview', opts),
      companyGet<any>('/staff/analytics/overview', opts),
      companyGet<any[]>('/staff/videos/jobs', opts),
      companyGet<any[]>('/tournaments', opts),
      companyGet<any[]>('/company-dashboard/courts', opts),
      companyGet<{ items: any[] }>('/company-dashboard/notifications/recent', opts),
      isSuperAdmin ? companyGet<any[]>('/referees', opts) : Promise.resolve([]),
      isSuperAdmin ? companyGet<any[]>('/company-dashboard/staff', opts) : Promise.resolve([]),
      isSuperAdmin ? companyGet<any[]>('/company-dashboard/open-matches', opts) : Promise.resolve([]),
    ]);

    if (overviewRes.status === 'fulfilled') setOverview(overviewRes.value);
    if (analyticsRes.status === 'fulfilled') setAnalytics(analyticsRes.value);
    if (jobsRes.status === 'fulfilled') setJobs(jobsRes.value);
    if (tournamentsRes.status === 'fulfilled') setTournaments(tournamentsRes.value);
    if (courtsRes.status === 'fulfilled') {
      setCourts(courtsRes.value);
      if (!tCourtId && courtsRes.value.length > 0) setTCourtId(courtsRes.value[0].id);
      if (!tplCourtId && courtsRes.value.length > 0) setTplCourtId(courtsRes.value[0].id);
    }
    if (notifRes.status === 'fulfilled') setRecentNotifications(notifRes.value.items ?? []);
    if (refereesRes.status === 'fulfilled') setReferees(refereesRes.value);
    if (staffRes.status === 'fulfilled') setStaff(staffRes.value);
    if (openMatchesRes.status === 'fulfilled') setOpenMatches(openMatchesRes.value);

    const anyRejected = [overviewRes, analyticsRes, courtsRes].some((r) => r.status === 'rejected');
    if (anyRejected) {
      setNotice('Some dashboard data failed to load. Check that the Backend API is running and click Refresh.');
    }
  };

  const refreshJobs = async () => {
    const data = await companyGet<any[]>('/staff/videos/jobs', { fresh: true });
    setJobs(data);
  };

  const refreshTournaments = async () => {
    const data = await companyGet<any[]>('/tournaments', { fresh: true });
    setTournaments(data);
  };

  const refreshOpenMatches = async () => {
    if (getRole() !== 'SuperAdmin') return;
    const data = await companyGet<any[]>('/company-dashboard/open-matches', { fresh: true });
    setOpenMatches(data);
  };

  const refreshReferees = async () => {
    if (getRole() !== 'SuperAdmin') return;
    const data = await companyGet<any[]>('/referees', { fresh: true });
    setReferees(data);
  };

  const refreshStaff = async () => {
    if (getRole() !== 'SuperAdmin') return;
    const data = await companyGet<any[]>('/company-dashboard/staff', { fresh: true });
    setStaff(data);
  };

  const refreshNotifications = async () => {
    const data = await companyGet<{ items: any[] }>('/company-dashboard/notifications/recent', { fresh: true });
    setRecentNotifications(data.items ?? []);
  };

  const todayStamp = new Date().toISOString().slice(0, 10);

  const buildProfitSummaryRows = () => [
    { Metric: 'Period From', Value: analytics?.fromDate ?? '-' },
    { Metric: 'Period To', Value: analytics?.toDate ?? '-' },
    { Metric: 'Total Revenue (30d EGP)', Value: Number(analytics?.totalRevenueEgp ?? 0) },
    { Metric: 'Booked Hours (30d)', Value: Number(analytics?.totalBookedHours ?? 0) },
    { Metric: 'Total Venues', Value: Number(overview?.totalVenues ?? 0) },
    { Metric: 'Total Courts', Value: Number(overview?.totalCourts ?? courts.length) },
    { Metric: 'Total Reservations', Value: Number(overview?.totalReservations ?? 0) },
    { Metric: 'Active Open Matches', Value: Number(overview?.activeOpenMatches ?? openMatches.length) },
    { Metric: 'Yalla Match Tournaments', Value: Number(overview?.yallaMatchTournaments ?? tournaments.length) },
    { Metric: 'Registered Customers', Value: Number(overview?.totalCustomers ?? 0) },
    { Metric: 'Active Players (30d)', Value: Number(analytics?.activePlayers ?? 0) },
    { Metric: 'Returning Players (30d)', Value: Number(analytics?.returningPlayers ?? 0) },
    { Metric: 'Open Match Fill Rate (%)', Value: Number(analytics?.openMatchFillRatePercent ?? 0) },
    { Metric: 'Open Match Cancel Rate (%)', Value: Number(analytics?.openMatchCancellationRatePercent ?? 0) },
    { Metric: 'Total Staff', Value: Number(overview?.totalStaff ?? staff.length) },
    { Metric: 'Total Referees', Value: Number(overview?.totalReferees ?? referees.length) },
  ];

  const buildCourtsRevenueRows = () => {
    const analyticsMap = new Map<string, any>((analytics?.courts ?? []).map((c: any) => [c.courtId, c]));
    return courts.map((c: any) => {
      const stat = analyticsMap.get(c.id);
      return {
        Court: c.name,
        Venue: c.venueName || 'Venue',
        Area: c.place,
        Sport: c.sportType,
        'Hourly Price (EGP)': Number(c.price ?? 0),
        'Booked Hours (30d)': Number(stat?.bookedHours ?? 0),
        'Occupancy (%)': Number(stat?.occupancyPercent ?? 0),
        'Revenue (30d EGP)': Number(stat?.revenueEgp ?? 0),
        Status: c.isActive ? 'Active' : 'Inactive',
        'Payment Phone': c.paymentPhone || '-',
      };
    });
  };

  const buildOpenMatchRows = () =>
    openMatches.map((m: any) => {
      const joined = Number(m.joinedCount ?? 0);
      const price = Number(m.perPlayerPrice ?? 0);
      return {
        Date: m.date,
        Time: `${m.fromHour}:00-${m.toHour + 1}:00`,
        Title: m.title || m.courtName,
        Court: m.courtName,
        Venue: m.venueName || '-',
        'Ladies Only': m.isLadiesOnly ? 'Yes' : 'No',
        Recorded: m.isRecorded ? 'Yes' : 'No',
        'Players Joined': joined,
        'Max Players': Number(m.maxPlayers ?? 0),
        'Price Per Player (EGP)': price,
        'Estimated Revenue (EGP)': joined * price,
        Referee: m.referee ? `${m.referee.fullName} (${m.referee.area})` : 'Unassigned',
        Status: m.status,
      };
    });

  const buildTournamentRows = () =>
    tournaments.map((t: any) => {
      const teams = Number(t.registeredTeamsCount ?? 0);
      const fee = Number(t.teamShareAmount ?? 0);
      return {
        Title: t.title,
        Format: t.format,
        Court: t.courtName || '-',
        Date: t.date || '-',
        'Registered Teams': teams,
        'Max Teams': Number(t.maxTeams ?? 0),
        'Team Fee (EGP)': fee,
        'Estimated Revenue (EGP)': teams * fee,
        Status: t.status,
      };
    });

  const buildStaffRows = () =>
    staff.map((s: any) => ({
      Email: s.email,
      Role: 'Company Staff',
      Status: s.isActive ? 'Active' : 'Inactive',
      'Created At': s.createdAtUtc ? String(s.createdAtUtc).slice(0, 10) : '-',
    }));

  const buildRefereeRows = () =>
    referees.map((r: any) => ({
      'Full Name': r.fullName,
      Email: r.email,
      Area: r.area,
      Status: r.isActive === false ? 'Inactive' : 'Active',
    }));

  const buildVideoJobRows = () =>
    jobs.map((j: any) => ({
      Title: j.title,
      'Match ID': j.matchId,
      Status: j.status,
      'YouTube URL': j.youtubeUrl || '-',
      'Created At': j.createdAtUtc ? String(j.createdAtUtc).slice(0, 10) : '-',
    }));

  const buildNotificationRows = () =>
    recentNotifications.map((n: any) => ({
      Title: n.title,
      Message: n.body,
      Audience: n.targetRole || 'All',
      'Created At': n.createdAtUtc ? String(n.createdAtUtc).slice(0, 16).replace('T', ' ') : '-',
    }));

  const handleExportAllWorkbook = () => {
    exportExcelWorkbook(`YallaMatch-Company-Report-${todayStamp}.xlsx`, [
      { name: 'Profits & Summary', rows: buildProfitSummaryRows() },
      { name: 'Courts & Revenue', rows: buildCourtsRevenueRows() },
      { name: 'Open Matches', rows: buildOpenMatchRows() },
      { name: 'Tournaments', rows: buildTournamentRows() },
      { name: 'Staff', rows: buildStaffRows() },
      { name: 'Referees', rows: buildRefereeRows() },
      { name: 'Video Jobs', rows: buildVideoJobRows() },
      { name: 'Notifications', rows: buildNotificationRows() },
    ]);
    setNotice('Exported full multi-sheet Excel workbook (.xlsx).');
  };

  useEffect(() => {
    if (token) void loadData();
  }, [token]);

  const visibleTabs = useMemo(
    () => NAV_ITEMS.filter((n) => !n.adminOnly || role === 'SuperAdmin'),
    [role],
  );
  const handleSelectTab = useCallback((next: Tab) => setTab(next), []);
  const handleLogout = useCallback(() => {
    clearSession();
    setToken(null);
  }, []);

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoggingIn(true);
    setLoginError('');
    try {
      const s = await companyLogin(email, password);
      setToken(s.token);
      setRole(s.role);
    } catch (err: any) {
      const msg = err?.message || 'Invalid email or password. Please try again.';
      setLoginError(
        msg.includes('Failed to fetch')
          ? 'Cannot connect to Backend API (http://localhost:5000). Run run-all.ps1 first.'
          : msg,
      );
    } finally {
      setLoggingIn(false);
    }
  };

  if (!token) {
    return (
      <main className="login-shell relative">
        <button
          type="button"
          onClick={() => setDark((d) => !d)}
          aria-label="Toggle theme"
          className="fixed top-5 right-5 z-20 flex h-9 w-9 items-center justify-center rounded-full border border-border/60 dark:border-white/10 bg-card/70 dark:bg-white/[0.06] backdrop-blur-md text-foreground hover:bg-accent/50 transition-colors cursor-pointer"
        >
          {dark ? <Sun className="h-4 w-4 text-amber-400" /> : <Moon className="h-4 w-4" />}
        </button>

        <section className="login-hero-frame">
          <svg
            className="pointer-events-none absolute inset-0 h-full w-full opacity-20 dark:opacity-15"
            viewBox="0 0 600 720"
            preserveAspectRatio="none"
            aria-hidden="true"
          >
            <rect x="2" y="2" width="596" height="716" rx="22" fill="none" stroke="currentColor" strokeWidth="1.5" />
            <line x1="2" y1="360" x2="598" y2="360" stroke="currentColor" strokeWidth="1.5" />
            <circle cx="300" cy="360" r="68" fill="none" stroke="currentColor" strokeWidth="1.5" />
            <rect x="170" y="2" width="260" height="105" fill="none" stroke="currentColor" strokeWidth="1.5" />
            <rect x="170" y="613" width="260" height="105" fill="none" stroke="currentColor" strokeWidth="1.5" />
          </svg>

          <div className="relative z-10">
            <YallaMatchLogo size="md" wordmarkClassName="text-base tracking-[0.07em]" />
          </div>

          <div className="login-copy">
            <h1>
              Lead the league.
              <br />
              Own the platform.
            </h1>
            <p className="mt-3 text-sm font-medium text-muted-foreground">Yalla Match by zspark</p>
            <div className="login-points text-foreground/90">
              <span>
                <i className="h-2 w-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#4ade80]" />
                Match footage, ffmpeg trimming & YouTube uploads
              </span>
              <span>
                <i className="h-2 w-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#4ade80]" />
                Company tournaments, 7-day open matches & analytics
              </span>
              <span>
                <i className="h-2 w-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#4ade80]" />
                Area-based referee auto-assignment & staff RBAC
              </span>
            </div>
          </div>

          <div className="relative z-10 text-xs text-muted-foreground/70">
            Yalla Match HQ · Staff & SuperAdmin Portal
          </div>
        </section>

        <section className="login-panel">
          <form onSubmit={handleLogin} className="login-card">
            <div className="mobile-brand">
              <YallaMatchLogo size="md" />
            </div>
            <h2>Welcome back</h2>
            <p className="login-subtitle">Sign in to the Yalla Match company dashboard</p>
            {loginError && <p className="login-error">{loginError}</p>}
            <label>
              Email
              <input
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                type="email"
                placeholder="superadmin@yallamatch.local"
                required
              />
            </label>
            <label>
              Password
              <input
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                type="password"
                placeholder="Enter your password"
                required
              />
            </label>
            <button className="login-submit" disabled={loggingIn}>
              {loggingIn ? 'Signing in…' : 'Sign In'}
            </button>
          </form>
        </section>
      </main>
    );
  }

  const today = new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });
  const adminEmail = localStorage.getItem('ym-company-email') || 'Company';
  const avatarInitial = adminEmail.trim().charAt(0).toUpperCase() || 'Y';

  return (
    <div className="liquid-dashboard-shell flex h-screen overflow-hidden bg-background">
      <CompanyNavigation
        navItems={visibleTabs}
        activeTab={tab}
        role={role}
        onSelectTab={handleSelectTab}
        onLogout={handleLogout}
      />

      {/* Main Content */}
      <main className="liquid-main-surface flex-1 overflow-y-auto relative pb-24 md:pb-10">
        <div className="pointer-events-none fixed inset-0 md:left-60 z-0 overflow-hidden opacity-[0.045] dark:opacity-[0.055]">
          <svg viewBox="0 0 1000 700" preserveAspectRatio="xMidYMid slice" className="h-full w-full" fill="none" aria-hidden="true">
            <line x1="500" y1="0" x2="500" y2="700" stroke="#16a34a" strokeWidth="1.5" />
            <circle cx="500" cy="350" r="115" stroke="#16a34a" strokeWidth="1.5" />
            <circle cx="500" cy="350" r="4" fill="#16a34a" />
          </svg>
        </div>

        <div className="liquid-topbar-gutter sticky top-0 z-30 px-3 pt-1 pb-1 md:px-5 md:pt-3.5 md:pb-1.5 pointer-events-none">
          <header className="liquid-topbar pointer-events-auto rounded-[20px] flex h-14 items-center justify-between px-4">
            <div className="flex items-center gap-3">
              <div className="flex items-center md:hidden">
                <YallaMatchLogo size="sm" wordmarkClassName="text-xs tracking-[0.06em]" />
              </div>
              <div className="hidden md:flex items-center gap-2 text-sm text-muted-foreground font-medium">
                <CalendarDays className="h-4 w-4 text-emerald-500" />
                <span>{today}</span>
              </div>
            </div>

            <div className="flex items-center gap-2.5">
              <button
                type="button"
                onClick={handleExportAllWorkbook}
                className="flex h-9 items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
              >
                <FileSpreadsheet className="h-3.5 w-3.5" />
                Export All Excel
              </button>
              <button
                type="button"
                onClick={() => void loadData(true)}
                className="flex h-9 items-center gap-1.5 rounded-full border border-border/60 dark:border-white/10 bg-card/60 px-3 text-xs font-medium hover:bg-accent/50 transition-colors cursor-pointer"
              >
                <RefreshCw className="h-3.5 w-3.5" />
                Refresh
              </button>
              <button
                type="button"
                onClick={() => setDark((d) => !d)}
                aria-label="Toggle theme"
                className="flex h-9 w-9 items-center justify-center rounded-full border border-border/60 dark:border-white/10 bg-card/60 hover:bg-accent/50 transition-colors cursor-pointer"
              >
                {dark ? <Sun className="h-4 w-4 text-amber-400" /> : <Moon className="h-4 w-4 text-foreground/80" />}
              </button>
              <div className="hidden sm:flex items-center gap-2 rounded-full border border-border/60 dark:border-white/10 bg-card/60 pl-1.5 pr-3 py-1">
                <span className="flex h-7 w-7 items-center justify-center rounded-full bg-emerald-500/20 text-emerald-500 text-xs font-bold">
                  {avatarInitial}
                </span>
                <span className="text-xs font-semibold">{role === 'SuperAdmin' ? 'Super Admin' : 'Company Staff'}</span>
              </div>
            </div>
          </header>
        </div>

        <div className="relative z-10 px-4 md:px-6 pt-4 space-y-6">
          {notice && (
            <div className="rounded-2xl border border-emerald-500/30 bg-emerald-500/10 px-4 py-3 text-sm text-emerald-700 dark:text-emerald-400">
              {notice}
            </div>
          )}

          {tab === 'analytics' && (
            <div className="space-y-6">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Company Analytics & Profits</h1>
                  <p className="text-sm text-muted-foreground">Live platform KPIs across venues, revenue, players, and team operations</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelWorkbook(`YallaMatch-Profits-Analytics-${todayStamp}.xlsx`, [
                      { name: 'Profits & Summary', rows: buildProfitSummaryRows() },
                      { name: 'Courts & Revenue', rows: buildCourtsRevenueRows() },
                    ]);
                    setNotice('Exported Profits & Analytics Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Profits Excel
                </button>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
                <StatCard title="Venues / Courts" value={`${overview?.totalVenues ?? 0} / ${overview?.totalCourts ?? courts.length}`} icon={<BarChart3 className="h-4 w-4 text-emerald-500" />} pill="Active" onClick={() => setSelectedKpi('courts')} />
                <StatCard title="Booked Hours (30d)" value={`${analytics?.totalBookedHours ?? 0}h`} icon={<CalendarClock className="h-4 w-4 text-emerald-500" />} pill="Reservations" onClick={() => setSelectedKpi('hours')} />
                <StatCard title="Total Revenue (30d)" value={`${analytics?.totalRevenueEgp ?? 0} EGP`} icon={<Trophy className="h-4 w-4 text-emerald-500" />} pill="Verified" onClick={() => setSelectedKpi('revenue')} />
                <StatCard title="Open Match Fill Rate" value={`${analytics?.openMatchFillRatePercent ?? 0}%`} icon={<Users className="h-4 w-4 text-emerald-500" />} pill={`${analytics?.activePlayers ?? 0} active`} onClick={() => setSelectedKpi('openMatches')} />
              </div>

              <div data-slot="card" className="rounded-[20px] border p-5 space-y-3">
                <div className="flex items-center justify-between">
                  <div>
                    <h2 className="text-base font-semibold">Court Occupancy & Revenue</h2>
                    <p className="text-xs text-muted-foreground">Live 30-day utilization across all platform courts</p>
                  </div>
                </div>
                <div className="space-y-3 pt-1">
                  {(analytics?.courts ?? []).map((c: any) => {
                    const pct = Math.min(100, Math.max(0, Number(c.occupancyPercent ?? 0)));
                    return (
                      <div key={c.courtId} className="rounded-xl border border-border/50 px-4 py-3 text-sm space-y-2">
                        <div className="flex items-center justify-between gap-2">
                          <span><strong>{c.venueName}</strong> — {c.courtName}</span>
                          <span className="text-xs text-muted-foreground tabular-nums">
                            {c.bookedHours}h • {pct}% • <strong className="text-emerald-600 dark:text-emerald-400">{c.revenueEgp} EGP</strong>
                          </span>
                        </div>
                        <div className="h-1.5 w-full rounded-full bg-muted overflow-hidden">
                          <div className="h-full rounded-full bg-emerald-500 transition-all duration-300" style={{ width: `${pct}%` }} />
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            </div>
          )}

          {tab === 'courts' && (
            <div className="space-y-5">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">All Platform Courts ({courts.length})</h1>
                  <p className="text-sm text-muted-foreground">Every court across all venues in Yalla Match</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelSheet(`YallaMatch-Courts-${todayStamp}.xlsx`, 'Courts & Revenue', buildCourtsRevenueRows());
                    setNotice('Exported Courts & Revenue Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Courts Excel
                </button>
              </div>
              <div data-slot="card" className="rounded-[20px] border p-5 space-y-2">
                {courts.length === 0 ? (
                  <p className="text-sm text-muted-foreground">No courts loaded yet.</p>
                ) : (
                  courts.map((c: any) => (
                    <button
                      key={c.id}
                      type="button"
                      onClick={() => setSelectedCourt(c)}
                      className="w-full text-left flex items-center justify-between rounded-xl border border-border/50 px-4 py-3 text-sm hover:border-emerald-500/40 hover:bg-emerald-500/5 transition-colors cursor-pointer"
                    >
                      <div>
                        <strong>{c.name}</strong> — {c.venueName || 'Venue'} ({c.place})
                        <div className="text-xs text-muted-foreground">{c.sportType} • {c.price} EGP/hr</div>
                      </div>
                      <span className="rounded-full bg-emerald-500/15 text-emerald-500 px-3 py-0.5 text-xs font-semibold">
                        {c.isActive ? 'Active' : 'Inactive'}
                      </span>
                    </button>
                  ))
                )}
              </div>
            </div>
          )}

          {tab === 'videos' && (
            <div className="space-y-5">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Match Videos & YouTube Queue</h1>
                  <p className="text-sm text-muted-foreground">Upload footage; background worker trims via ffmpeg and links MatchVideo</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelSheet(`YallaMatch-Video-Jobs-${todayStamp}.xlsx`, 'Video Jobs', buildVideoJobRows());
                    setNotice('Exported Video Jobs Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Videos Excel
                </button>
              </div>
              <form
                data-slot="card" className="rounded-[20px] border p-5 grid grid-cols-1 md:grid-cols-4 gap-3 items-end"
                onSubmit={async (e) => {
                  e.preventDefault();
                  if (!matchId || !videoTitle || !videoFile) return;
                  const bytes = new Uint8Array(await videoFile.arrayBuffer());
                  let bin = '';
                  for (let i = 0; i < bytes.byteLength; i++) bin += String.fromCharCode(bytes[i]);
                  await companySend('/staff/videos/upload', 'POST', {
                    matchId,
                    title: videoTitle,
                    fileName: videoFile.name,
                    base64Content: btoa(bin),
                  });
                  setNotice('Video queued for background YouTube upload.');
                  setVideoTitle('');
                  await refreshJobs();
                }}
              >
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Match ID (UUID)" value={matchId} onChange={(e) => setMatchId(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Video Title" value={videoTitle} onChange={(e) => setVideoTitle(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" type="file" accept="video/*" onChange={(e) => setVideoFile(e.target.files?.[0] ?? null)} />
                <button type="submit" className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold px-4 py-2 text-sm flex items-center justify-center gap-2 cursor-pointer">
                  <Upload className="h-4 w-4" /> Queue Upload
                </button>
              </form>
              <div data-slot="card" className="rounded-[20px] border p-5 space-y-2">
                <h2 className="text-base font-semibold mb-2">Upload Jobs</h2>
                {jobs.map((j) => (
                  <button
                    key={j.jobId}
                    type="button"
                    onClick={() => setSelectedJob(j)}
                    className="w-full text-left flex items-center justify-between rounded-xl border border-border/50 px-4 py-2.5 text-sm hover:border-emerald-500/40 hover:bg-emerald-500/5 transition-colors cursor-pointer"
                  >
                    <span><strong>{j.title}</strong> • Match {j.matchId}</span>
                    <span className="text-emerald-500 font-medium">{j.status} {j.youtubeUrl ? `— ${j.youtubeUrl}` : ''}</span>
                  </button>
                ))}
              </div>
            </div>
          )}

          {tab === 'tournaments' && (
            <div className="space-y-5">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Yalla Match Tournaments</h1>
                  <p className="text-sm text-muted-foreground">Company-hosted leagues and knockout cups</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelSheet(`YallaMatch-Tournaments-${todayStamp}.xlsx`, 'Tournaments', buildTournamentRows());
                    setNotice('Exported Tournaments Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Tournaments Excel
                </button>
              </div>
              <form
                data-slot="card" className="rounded-[20px] border p-5 grid grid-cols-1 md:grid-cols-4 gap-3"
                onSubmit={async (e) => {
                  e.preventDefault();
                  await companySend('/tournaments/company', 'POST', {
                    courtId: tCourtId,
                    title: tTitle,
                    format: tFormat,
                    date: tDate,
                    fromHour: 19,
                    toHour: 21,
                    maxTeams: tMaxTeams,
                    teamShareAmount: tFee,
                  });
                  setNotice('Yalla Match tournament created.');
                  setTTitle('');
                  await refreshTournaments();
                }}
              >
                <select className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" value={tCourtId} onChange={(e) => setTCourtId(e.target.value)}>
                  {courts.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                </select>
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Tournament Title" value={tTitle} onChange={(e) => setTTitle(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" value={tFormat} onChange={(e) => setTFormat(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" type="date" value={tDate} onChange={(e) => setTDate(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" type="number" value={tMaxTeams} onChange={(e) => setTMaxTeams(Number(e.target.value))} placeholder="Max Teams" />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" type="number" value={tFee} onChange={(e) => setTFee(Number(e.target.value))} placeholder="Fee EGP" />
                <button type="submit" className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold px-4 py-2 text-sm flex items-center justify-center gap-2 cursor-pointer">
                  <Plus className="h-4 w-4" /> Create Tournament
                </button>
              </form>
              <div data-slot="card" className="rounded-[20px] border p-5 space-y-2">
                {tournaments.map((t) => (
                  <button
                    key={t.id}
                    type="button"
                    onClick={() => setSelectedTournament(t)}
                    className="w-full text-left flex items-center justify-between rounded-xl border border-border/50 px-4 py-2.5 text-sm hover:border-emerald-500/40 hover:bg-emerald-500/5 transition-colors cursor-pointer"
                  >
                    <span><strong>{t.title}</strong> ({t.format}) — {t.courtName}</span>
                    <span className="text-muted-foreground">{t.status} • {t.registeredTeamsCount}/{t.maxTeams}</span>
                  </button>
                ))}
              </div>
            </div>
          )}

          {tab === 'templates' && (
            <div className="space-y-5">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Open Matches ({openMatches.length})</h1>
                  <p className="text-sm text-muted-foreground">Consecutive 1-hour Football Open Play slots generated daily, alternating Not Recorded then Recorded (e.g., 20:00–21:00 Not Recorded, 21:00–22:00 Recorded).</p>
                </div>
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={async () => {
                      if (!window.confirm('Remove ALL old Open Play matches and disable old auto-renew templates?')) return;
                      try {
                        const res = await companySend<any>('/company-dashboard/open-matches/purge-all', 'DELETE');
                        setOpenMatches([]);
                        setNotice(`Removed ${res?.deletedOpenMatches ?? 0} Open Play match(es) and disabled ${res?.disabledTemplates ?? 0} old template(s).`);
                      } catch (err: any) {
                        setNotice(err?.message || 'Failed to purge Open Play.');
                      }
                    }}
                    className="flex items-center gap-1.5 rounded-full border border-red-500/40 bg-red-500/10 text-red-500 px-3.5 py-2 text-xs font-semibold hover:bg-red-500/20 transition-colors cursor-pointer"
                  >
                    Clear All Open Play
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      exportExcelSheet(`YallaMatch-Open-Matches-${todayStamp}.xlsx`, 'Open Matches', buildOpenMatchRows());
                      setNotice('Exported Open Matches Excel sheet.');
                    }}
                    className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                  >
                    <FileSpreadsheet className="h-3.5 w-3.5" /> Export Matches Excel
                  </button>
                </div>
              </div>

              <form
                data-slot="card" className="rounded-[20px] border p-5 space-y-4"
                onSubmit={async (e) => {
                  e.preventDefault();
                  const targetCourtId = tplCourtId || courts.find((c) => c.sportType === 'Football')?.id || '';
                  if (!targetCourtId) return;
                  const fromH = Math.max(0, Math.min(22, Number(tplFromHour)));
                  const toH = Math.max(fromH, Math.min(23, Number(tplToHour)));
                  const daysCsv = tplDays.length > 0 ? tplDays.join(',') : '0,1,2,3,4,5,6';
                  await companySend(`/open-matches/templates/${targetCourtId}`, 'PUT', {
                    isEnabled: true,
                    fromHour: fromH,
                    toHour: toH,
                    maxPlayers: Number(tplMaxPlayers) || 10,
                    perPlayerPrice: Number(tplPrice) || 65,
                    daysAhead: 7,
                    isRecorded: tplIsRecorded,
                    isLadiesOnly: tplLadiesOnly,
                    daysOfWeekCsv: daysCsv,
                  });
                  setNotice(`Open Play schedule saved (${fromH}:00–${toH + 1}:00, ${tplDays.length === 7 ? 'All Days' : `${tplDays.length} day(s)`}, ${tplIsRecorded ? 'Recording Allowed' : 'Not Recorded'}).`);
                  await refreshOpenMatches();
                }}
              >
                <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-5 gap-3">
                  <select
                    className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm"
                    value={tplCourtId || courts.find((c) => c.sportType === 'Football')?.id || ''}
                    onChange={(e) => setTplCourtId(e.target.value)}
                  >
                    {courts.filter((c) => c.sportType === 'Football').map((c) => (
                      <option key={c.id} value={c.id}>{c.name}</option>
                    ))}
                  </select>
                  <input
                    className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm"
                    type="number"
                    min={0}
                    max={22}
                    value={tplFromHour}
                    onChange={(e) => {
                      const val = Number(e.target.value);
                      setTplFromHour(val);
                      if (tplToHour <= val) setTplToHour(Math.min(23, val + 1));
                    }}
                    placeholder="From Hour (0-22)"
                  />
                  <input
                    className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm"
                    type="number"
                    min={tplFromHour + 1}
                    max={23}
                    value={tplToHour}
                    onChange={(e) => setTplToHour(Number(e.target.value))}
                    placeholder="Last Slot Hour (e.g. 21 = ends 22:00)"
                  />
                  <input
                    className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm"
                    type="number"
                    min={4}
                    max={24}
                    value={tplMaxPlayers}
                    onChange={(e) => setTplMaxPlayers(Number(e.target.value))}
                    placeholder="Max Players"
                  />
                  <input
                    className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm"
                    type="number"
                    min={10}
                    value={tplPrice}
                    onChange={(e) => setTplPrice(Number(e.target.value))}
                    placeholder="Price / Player (EGP)"
                  />
                </div>
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div className="flex flex-wrap items-center gap-1.5 text-xs">
                    {Array.from(
                      { length: Math.max(1, Math.min(23, tplToHour) - Math.max(0, tplFromHour) + 1) },
                      (_, idx) => {
                        const h = Math.max(0, tplFromHour) + idx;
                        if (h > 23) return null;
                        const rec = tplIsRecorded && idx % 2 === 1;
                        return (
                          <span
                            key={h}
                            className={`rounded-full px-2.5 py-1 font-medium ${
                              rec
                                ? 'bg-emerald-500/15 text-emerald-700 dark:text-emerald-400'
                                : 'bg-muted dark:bg-white/10 text-muted-foreground'
                            }`}
                          >
                            {h}:00–{h + 1}:00 • {rec ? 'Recorded' : 'Not Recorded'}
                          </span>
                        );
                      }
                    )}
                  </div>
                  <div className="flex flex-wrap items-center gap-1.5">
                    {[
                      { id: '0', label: 'Sun' },
                      { id: '1', label: 'Mon' },
                      { id: '2', label: 'Tue' },
                      { id: '3', label: 'Wed' },
                      { id: '4', label: 'Thu' },
                      { id: '5', label: 'Fri' },
                      { id: '6', label: 'Sat' },
                    ].map((d) => {
                      const active = tplDays.includes(d.id);
                      return (
                        <button
                          key={d.id}
                          type="button"
                          onClick={() =>
                            setTplDays((prev) =>
                              prev.includes(d.id)
                                ? prev.length > 1 ? prev.filter((x) => x !== d.id) : prev
                                : [...prev, d.id].sort((a, b) => Number(a) - Number(b)),
                            )
                          }
                          className={`rounded-full px-3 py-1.5 text-xs font-semibold border transition-colors cursor-pointer ${
                            active
                              ? 'border-emerald-500/50 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400'
                              : 'border-border/70 bg-background/60 text-muted-foreground hover:text-foreground'
                          }`}
                        >
                          {d.label}
                        </button>
                      );
                    })}
                  </div>
                  <div className="flex flex-wrap items-center gap-2">
                    <button
                      type="button"
                      onClick={() => setTplIsRecorded((v) => !v)}
                      className={`rounded-full px-3.5 py-2 text-xs font-semibold border transition-colors cursor-pointer ${
                        tplIsRecorded
                          ? 'border-emerald-500/50 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400'
                          : 'border-border/70 bg-background/60 text-muted-foreground hover:text-foreground'
                      }`}
                    >
                      {tplIsRecorded ? 'Recording Allowed ✓' : 'No Recording'}
                    </button>
                    <button
                      type="button"
                      onClick={() => setTplLadiesOnly((v) => !v)}
                      className={`rounded-full px-3.5 py-2 text-xs font-semibold border transition-colors cursor-pointer ${
                        tplLadiesOnly
                          ? 'border-pink-500/50 bg-pink-500/15 text-pink-600 dark:text-pink-400'
                          : 'border-border/70 bg-background/60 text-muted-foreground hover:text-foreground'
                      }`}
                    >
                      {tplLadiesOnly ? 'Ladies Only (بنات فقط) ✓' : 'Mixed (للجميع)'}
                    </button>
                    <button
                      type="submit"
                      className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold px-4 py-2 text-sm flex items-center gap-2 cursor-pointer"
                    >
                      <Plus className="h-4 w-4" /> Save & Generate Open Play
                    </button>
                  </div>
                </div>
              </form>

              <div data-slot="card" className="rounded-[20px] border p-5 space-y-3">
                <h2 className="text-base font-semibold">Active Open Matches ({openMatches.length})</h2>
                {openMatches.length === 0 ? (
                  <p className="text-sm text-muted-foreground">No open matches yet. Waiting for Football court owners to approve Open Play.</p>
                ) : (
                  openMatches.map((m) => (
                    <div key={m.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-border/50 px-4 py-2.5 text-sm">
                      <div>
                        <strong>{m.courtName}</strong> • {m.date} ({m.fromHour}:00–{m.toHour + 1}:00)
                        <span
                          className={`ml-2 rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${
                            m.isRecorded
                              ? 'bg-emerald-500/15 text-emerald-700 dark:text-emerald-400'
                              : 'bg-muted dark:bg-white/10 text-muted-foreground'
                          }`}
                        >
                          {m.isRecorded ? 'Recorded' : 'Not Recorded'}
                        </span>
                        {m.isLadiesOnly && (
                          <span className="ml-2 rounded-full border border-pink-500/35 bg-pink-500/15 text-pink-600 dark:text-pink-400 px-2.5 py-0.5 text-[11px] font-semibold">
                            Ladies Only
                          </span>
                        )}
                        <span className="ml-2 text-xs text-muted-foreground">
                          {m.joinedCount ?? 0}/{m.maxPlayers} players • {m.perPlayerPrice} EGP • {m.status}
                          {m.referee ? ` • Ref: ${m.referee.fullName} (${m.referee.area})` : ' • No Referee Assigned'}
                        </span>
                      </div>
                      <div className="flex items-center gap-2">
                        <button
                          type="button"
                          onClick={async () => {
                            try {
                              await companySend(`/open-matches/${m.id}/ladies-only`, 'PUT', {
                                isLadiesOnly: !m.isLadiesOnly,
                              });
                              setNotice(
                                !m.isLadiesOnly
                                  ? 'Marked as Ladies Only (بنات فقط).'
                                  : 'Changed to Mixed / All players.',
                              );
                              setOpenMatches((prev) =>
                                prev.map((item) => (item.id === m.id ? { ...item, isLadiesOnly: !m.isLadiesOnly } : item)),
                              );
                            } catch (err: any) {
                              setNotice(err?.message || 'Failed to update Ladies Only status.');
                            }
                          }}
                          className={`rounded-full px-3 py-1 text-xs font-semibold border cursor-pointer ${
                            m.isLadiesOnly
                              ? 'border-pink-500/40 bg-pink-500/15 text-pink-600 dark:text-pink-400'
                              : 'border-border/70 bg-background/60 text-muted-foreground hover:text-foreground'
                          }`}
                        >
                          {m.isLadiesOnly ? 'Ladies Only ✓' : 'Make Ladies Only'}
                        </button>
                        <button
                          type="button"
                          onClick={() => setSelectedOpenMatch(m)}
                          className="rounded-full border border-emerald-500/40 bg-emerald-500/10 text-emerald-700 dark:text-emerald-400 px-3 py-1 text-xs font-semibold cursor-pointer"
                        >
                          View Players & Ref
                        </button>
                        {m.status !== 'Cancelled' && (
                          <button
                            type="button"
                            onClick={async () => {
                              await companySend(`/open-matches/${m.id}/admin-cancel`, 'POST');
                              setNotice(`Cancelled open match on ${m.date} and issued refunds.`);
                              setSelectedOpenMatch(null);
                              setOpenMatches((prev) =>
                                prev.map((item) => (item.id === m.id ? { ...item, status: 'Cancelled' } : item)),
                              );
                            }}
                            className="rounded-full border border-red-500/30 bg-red-500/10 text-red-400 px-3 py-1 text-xs font-semibold cursor-pointer"
                          >
                            Cancel & Refund
                          </button>
                        )}
                      </div>
                    </div>
                  ))
                )}
              </div>
            </div>
          )}

          {tab === 'referees' && (
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Referees ({referees.length})</h1>
                  <p className="text-sm text-muted-foreground">Manage match referees and coverage areas</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelSheet(`YallaMatch-Referees-${todayStamp}.xlsx`, 'Referees', buildRefereeRows());
                    setNotice('Exported Referees Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Referees Excel
                </button>
              </div>
              <form
                data-slot="card" className="rounded-[20px] border p-5 flex flex-wrap gap-3"
                onSubmit={async (e) => {
                  e.preventDefault();
                  await companySend('/referees', 'POST', { fullName: refName, email: refEmail, password: 'Ref@12345', area: refArea });
                  setRefName('');
                  setRefEmail('');
                  setNotice(`Referee added to area ${refArea}.`);
                  await refreshReferees();
                }}
              >
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Full Name" value={refName} onChange={(e) => setRefName(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Email" value={refEmail} onChange={(e) => setRefEmail(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Area" value={refArea} onChange={(e) => setRefArea(e.target.value)} />
                <button type="submit" className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold px-4 py-2 text-sm flex items-center gap-2 cursor-pointer">
                  <Plus className="h-4 w-4" /> Add Referee
                </button>
              </form>
              <div data-slot="card" className="rounded-[20px] border p-5 space-y-2">
                {referees.map((r) => (
                  <button
                    key={r.userId}
                    type="button"
                    onClick={() => setSelectedReferee(r)}
                    className="w-full text-left flex items-center justify-between rounded-xl border border-border/50 px-4 py-2.5 text-sm hover:border-emerald-500/40 hover:bg-emerald-500/5 transition-colors cursor-pointer"
                  >
                    <span><strong>{r.fullName}</strong> ({r.email})</span>
                    <span className="rounded-full bg-emerald-500/15 text-emerald-500 px-3 py-0.5 text-xs font-semibold">{r.area}</span>
                  </button>
                ))}
              </div>
            </div>
          )}

          {tab === 'staff' && (
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Company Staff ({staff.length})</h1>
                  <p className="text-sm text-muted-foreground">Manage staff accounts and operational access</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelSheet(`YallaMatch-Staff-${todayStamp}.xlsx`, 'Staff', buildStaffRows());
                    setNotice('Exported Staff Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Staff Excel
                </button>
              </div>
              <form
                data-slot="card" className="rounded-[20px] border p-5 flex flex-wrap gap-3"
                onSubmit={async (e) => {
                  e.preventDefault();
                  await companySend('/company-dashboard/staff', 'POST', { fullName: staffName, email: staffEmail, password: 'Staff@12345' });
                  setStaffName('');
                  setStaffEmail('');
                  setNotice('Staff account created.');
                  await refreshStaff();
                }}
              >
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Full Name" value={staffName} onChange={(e) => setStaffName(e.target.value)} />
                <input className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm" placeholder="Email" value={staffEmail} onChange={(e) => setStaffEmail(e.target.value)} />
                <button type="submit" className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold px-4 py-2 text-sm flex items-center gap-2 cursor-pointer">
                  <Plus className="h-4 w-4" /> Add Staff
                </button>
              </form>
              <div data-slot="card" className="rounded-[20px] border p-5 space-y-2">
                {staff.map((s) => (
                  <div key={s.userId} className="flex items-center justify-between rounded-xl border border-border/50 px-4 py-2.5 text-sm">
                    <span>{s.email}</span>
                    <span className="text-emerald-500 font-medium">{s.isActive ? 'Active' : 'Inactive'}</span>
                  </div>
                ))}
              </div>
            </div>
          )}

          {tab === 'notifications' && (
            <div className="space-y-5">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h1 className="text-2xl font-bold tracking-tight">Broadcast Notifications ({recentNotifications.length})</h1>
                  <p className="text-sm text-muted-foreground">Send announcements to players and referees</p>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    exportExcelSheet(`YallaMatch-Notifications-${todayStamp}.xlsx`, 'Notifications', buildNotificationRows());
                    setNotice('Exported Notifications Excel sheet.');
                  }}
                  className="flex items-center gap-1.5 rounded-full border border-emerald-500/40 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-3.5 py-2 text-xs font-semibold hover:bg-emerald-500/25 transition-colors cursor-pointer"
                >
                  <FileSpreadsheet className="h-3.5 w-3.5" /> Export Notifications Excel
                </button>
              </div>
              <form
                data-slot="card" className="rounded-[20px] border p-5 grid grid-cols-1 md:grid-cols-4 gap-3 items-end"
                onSubmit={async (e) => {
                  e.preventDefault();
                  const res = await companySend<any>('/company-dashboard/notifications/broadcast', 'POST', {
                    title: notifTitle,
                    body: notifBody,
                    targetRole: notifTarget,
                    type: 'ANNOUNCEMENT',
                  });
                  setNotifTitle('');
                  setNotifBody('');
                  setNotice(`Notification sent to ${res.sentCount} ${res.targetRole} user(s).`);
                  await refreshNotifications();
                }}
              >
                <label className="text-xs text-muted-foreground">
                  Title
                  <input
                    className="mt-1 w-full rounded-xl border border-border bg-background/70 px-3 py-2 text-sm text-foreground"
                    value={notifTitle}
                    onChange={(e) => setNotifTitle(e.target.value)}
                    placeholder="Ramadan Cup Open"
                    required
                  />
                </label>
                <label className="text-xs text-muted-foreground">
                  Message
                  <input
                    className="mt-1 w-full rounded-xl border border-border bg-background/70 px-3 py-2 text-sm text-foreground"
                    value={notifBody}
                    onChange={(e) => setNotifBody(e.target.value)}
                    placeholder="Registration is now live!"
                    required
                  />
                </label>
                <label className="text-xs text-muted-foreground">
                  Audience
                  <select
                    className="mt-1 w-full rounded-xl border border-border bg-background/70 px-3 py-2 text-sm text-foreground"
                    value={notifTarget}
                    onChange={(e) => setNotifTarget(e.target.value as 'Customer' | 'Referee' | 'All')}
                  >
                    <option value="Customer">Players (Customers)</option>
                    <option value="Referee">Referees</option>
                    <option value="All">All Players & Referees</option>
                  </select>
                </label>
                <button
                  type="submit"
                  className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white font-semibold px-4 py-2 text-sm flex items-center justify-center gap-2 cursor-pointer"
                >
                  <Send className="h-4 w-4" /> Send Broadcast
                </button>
              </form>

              <div data-slot="card" className="rounded-[20px] border p-5 space-y-2">
                <h2 className="text-base font-semibold">Recent Notifications ({recentNotifications.length})</h2>
                {recentNotifications.length === 0 ? (
                  <p className="text-sm text-muted-foreground">No notifications sent yet.</p>
                ) : (
                  recentNotifications.map((n) => (
                    <button
                      key={n.id}
                      type="button"
                      onClick={() => setSelectedNotification(n)}
                      className="w-full text-left flex flex-wrap items-center justify-between gap-2 rounded-xl border border-border/50 px-4 py-2.5 text-sm hover:border-emerald-500/40 hover:bg-emerald-500/5 transition-colors cursor-pointer"
                    >
                      <div>
                        <strong>{n.title}</strong> <span className="text-xs text-emerald-500">[{n.type}]</span>
                        <div className="text-xs text-muted-foreground">{n.body}</div>
                      </div>
                      <span className="text-xs text-muted-foreground">{String(n.createdAtUtc || '').split('T')[0]}</span>
                    </button>
                  ))
                )}
              </div>
            </div>
          )}
        </div>
      </main>

      {selectedOpenMatch && (
        <GlassModal
          title={`${selectedOpenMatch.courtName} — ${selectedOpenMatch.date}`}
          subtitle={`${selectedOpenMatch.fromHour}:00–${selectedOpenMatch.toHour + 1}:00 • ${selectedOpenMatch.joinedCount ?? 0}/${selectedOpenMatch.maxPlayers} players • ${selectedOpenMatch.isRecorded ? 'Recorded' : 'Not Recorded'} • ${selectedOpenMatch.status}`}
          onClose={() => setSelectedOpenMatch(null)}
        >
          <div className="rounded-xl border border-border/60 bg-background/40 p-3.5 text-sm">
            <strong>Assigned Referee: </strong>
            {selectedOpenMatch.referee ? (
              <span className="text-emerald-600 dark:text-emerald-400">
                {selectedOpenMatch.referee.fullName} ({selectedOpenMatch.referee.email}) — Area: {selectedOpenMatch.referee.area}
              </span>
            ) : (
              <span className="text-amber-400">No referee assigned yet for this area/slot.</span>
            )}
          </div>
          <div className="space-y-2 max-h-72 overflow-y-auto pr-1">
            <h4 className="text-sm font-semibold">Joined Players ({selectedOpenMatch.players?.length ?? 0})</h4>
            {(selectedOpenMatch.players ?? []).length === 0 ? (
              <p className="text-xs text-muted-foreground">No players have joined this match yet.</p>
            ) : (
              (selectedOpenMatch.players ?? []).map((p: any) => (
                <button
                  key={p.id}
                  type="button"
                  onClick={async () => {
                    if (!p.customerId) {
                      setNotice(`${p.playerName} is a guest player with no registered stats profile yet.`);
                      return;
                    }
                    try {
                      const prof = await companyGet<any>(`/players/${p.customerId}/profile`);
                      setSelectedPlayerProfile(prof);
                    } catch {
                      setNotice(`Could not load stats for ${p.playerName}.`);
                    }
                  }}
                  className="w-full text-left flex items-center justify-between rounded-xl border border-border/50 px-3.5 py-2 text-xs hover:border-emerald-500/40 hover:bg-emerald-500/5 transition-colors cursor-pointer"
                >
                  <div>
                    <strong>{p.playerName}</strong> {p.playerPhone ? `(${p.playerPhone})` : ''}
                    <span className="ml-2 rounded-full bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 px-2 py-0.5 font-semibold">
                      {p.assignedTeam || 'TeamA'}
                    </span>
                    {p.customerId && (
                      <span className="ml-2 text-[11px] text-emerald-600 dark:text-emerald-400/80 underline">View stats</span>
                    )}
                  </div>
                  <span className="text-muted-foreground">{p.amountDue} EGP • {p.paymentStatus}</span>
                </button>
              ))
            )}
          </div>
          {selectedOpenMatch.status !== 'Cancelled' && (
            <div className="flex justify-end pt-2">
              <button
                type="button"
                onClick={async () => {
                  await companySend(`/open-matches/${selectedOpenMatch.id}/admin-cancel`, 'POST');
                  setNotice(`Cancelled open match on ${selectedOpenMatch.date} and issued refunds.`);
                  setSelectedOpenMatch(null);
                  setOpenMatches((prev) =>
                    prev.map((item) => (item.id === selectedOpenMatch.id ? { ...item, status: 'Cancelled' } : item)),
                  );
                }}
                className="rounded-full border border-red-500/40 bg-red-500/15 text-red-400 px-4 py-2 text-xs font-semibold cursor-pointer"
              >
                Cancel Match & Issue Refunds
              </button>
            </div>
          )}
        </GlassModal>
      )}

      {selectedCourt && (
        <GlassModal
          title={selectedCourt.name}
          subtitle={`${selectedCourt.venueName || 'Venue'} • ${selectedCourt.place}`}
          onClose={() => setSelectedCourt(null)}
        >
          <div className="grid grid-cols-2 gap-3 text-sm">
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Sport</div>
              <div className="font-semibold">{selectedCourt.sportType}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Hourly Price</div>
              <div className="font-semibold text-emerald-600 dark:text-emerald-400">{selectedCourt.price} EGP/hr</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Status</div>
              <div className="font-semibold">{selectedCourt.isActive ? 'Active' : 'Inactive'}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Court ID</div>
              <div className="font-mono text-xs truncate">{selectedCourt.id}</div>
            </div>
          </div>
          <div className="flex flex-wrap justify-end gap-2 pt-2">
            {role === 'SuperAdmin' && (
              <button
                type="button"
                onClick={() => {
                  setTplCourtId(selectedCourt.id);
                  setSelectedCourt(null);
                  setTab('templates');
                }}
                className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white px-4 py-2 text-xs font-semibold cursor-pointer"
              >
                Configure 7-Day Open Match
              </button>
            )}
            <button
              type="button"
              onClick={() => {
                setSelectedCourt(null);
                setTab('videos');
              }}
              className="rounded-full border border-border/60 px-4 py-2 text-xs font-semibold cursor-pointer"
            >
              Go to Videos
            </button>
          </div>
        </GlassModal>
      )}

      {selectedJob && (
        <GlassModal
          title={selectedJob.title || 'Video Upload Job'}
          subtitle={`Match ID: ${selectedJob.matchId}`}
          onClose={() => setSelectedJob(null)}
        >
          <div className="space-y-2 text-sm">
            <div className="flex justify-between rounded-xl border border-border/50 px-3.5 py-2">
              <span className="text-muted-foreground">Status</span>
              <span className="font-semibold text-emerald-600 dark:text-emerald-400">{selectedJob.status}</span>
            </div>
            <div className="flex justify-between rounded-xl border border-border/50 px-3.5 py-2">
              <span className="text-muted-foreground">Job ID</span>
              <span className="font-mono text-xs">{selectedJob.jobId}</span>
            </div>
            {selectedJob.youtubeUrl && (
              <div className="rounded-xl border border-emerald-500/40 bg-emerald-500/10 px-3.5 py-2 text-xs break-all">
                <strong>YouTube URL:</strong> {selectedJob.youtubeUrl}
              </div>
            )}
            {selectedJob.errorMessage && (
              <div className="rounded-xl border border-red-500/40 bg-red-500/10 px-3.5 py-2 text-xs text-red-400">
                {selectedJob.errorMessage}
              </div>
            )}
          </div>
        </GlassModal>
      )}

      {selectedTournament && (
        <GlassModal
          title={selectedTournament.title}
          subtitle={`${selectedTournament.format} • ${selectedTournament.courtName}`}
          onClose={() => setSelectedTournament(null)}
        >
          <div className="grid grid-cols-2 gap-3 text-sm">
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Date</div>
              <div className="font-semibold">{selectedTournament.date}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Status</div>
              <div className="font-semibold text-emerald-600 dark:text-emerald-400">{selectedTournament.status}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Teams</div>
              <div className="font-semibold">{selectedTournament.registeredTeamsCount} / {selectedTournament.maxTeams}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Entry Fee</div>
              <div className="font-semibold">{selectedTournament.teamShareAmount ?? 0} EGP</div>
            </div>
          </div>
        </GlassModal>
      )}

      {selectedReferee && (
        <GlassModal
          title={selectedReferee.fullName}
          subtitle={`Area: ${selectedReferee.area}`}
          onClose={() => setSelectedReferee(null)}
        >
          <div className="space-y-2 text-sm">
            <div className="flex justify-between rounded-xl border border-border/50 px-3.5 py-2">
              <span className="text-muted-foreground">Email</span>
              <span className="font-medium">{selectedReferee.email}</span>
            </div>
            <div className="flex justify-between rounded-xl border border-border/50 px-3.5 py-2">
              <span className="text-muted-foreground">Assigned Area</span>
              <span className="font-semibold text-emerald-600 dark:text-emerald-400">{selectedReferee.area}</span>
            </div>
            <div className="flex justify-between rounded-xl border border-border/50 px-3.5 py-2">
              <span className="text-muted-foreground">Status</span>
              <span className="font-semibold">{selectedReferee.isActive ? 'Active' : 'Inactive'}</span>
            </div>
          </div>
        </GlassModal>
      )}

      {selectedNotification && (
        <GlassModal
          title={selectedNotification.title}
          subtitle={`${selectedNotification.type} • ${String(selectedNotification.createdAtUtc || '').split('T')[0]}`}
          onClose={() => setSelectedNotification(null)}
        >
          <p className="text-sm text-foreground/90 leading-relaxed">{selectedNotification.body}</p>
        </GlassModal>
      )}

      {selectedPlayerProfile && (
        <GlassModal
          title={selectedPlayerProfile.fullName || 'Player Stats'}
          subtitle={`${selectedPlayerProfile.totalMatches ?? 0} matches • Win rate ${selectedPlayerProfile.winRate ?? 0}%`}
          onClose={() => setSelectedPlayerProfile(null)}
        >
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5 text-sm">
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Goals</div>
              <div className="text-lg font-bold text-emerald-600 dark:text-emerald-400">{selectedPlayerProfile.totalGoals ?? 0}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Assists</div>
              <div className="text-lg font-bold text-emerald-600 dark:text-emerald-400">{selectedPlayerProfile.totalAssists ?? 0}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Wins</div>
              <div className="text-lg font-bold">{selectedPlayerProfile.wins ?? 0}</div>
            </div>
            <div className="rounded-xl border border-border/50 p-3">
              <div className="text-xs text-muted-foreground">Losses</div>
              <div className="text-lg font-bold">{selectedPlayerProfile.losses ?? 0}</div>
            </div>
          </div>
          <div className="space-y-2 max-h-56 overflow-y-auto pr-1">
            <h4 className="text-sm font-semibold">Recent Matches</h4>
            {(selectedPlayerProfile.recentMatches ?? []).length === 0 ? (
              <p className="text-xs text-muted-foreground">No recorded matches yet.</p>
            ) : (
              (selectedPlayerProfile.recentMatches ?? []).map((m: any, idx: number) => (
                <div key={m.matchId ?? idx} className="flex items-center justify-between rounded-xl border border-border/50 px-3 py-2 text-xs">
                  <div>
                    <strong>{m.courtName}</strong> ({m.date})
                    <span className="ml-2 text-muted-foreground">G: {m.goals} • A: {m.assists}</span>
                  </div>
                  <span className={m.isWinner ? 'text-emerald-600 dark:text-emerald-400 font-semibold' : 'text-muted-foreground'}>
                    {m.isWinner ? 'Win' : m.winningTeam === 'Draw' ? 'Draw' : 'Loss'}
                  </span>
                </div>
              ))
            )}
          </div>
        </GlassModal>
      )}

      {selectedKpi && (
        <GlassModal
          title={
            selectedKpi === 'courts'
              ? 'Venues & Active Courts'
              : selectedKpi === 'hours'
                ? 'Booked Hours Breakdown (30d)'
                : selectedKpi === 'revenue'
                  ? 'Platform Revenue Details'
                  : 'Open Matches & Player Retention'
          }
          subtitle={
            selectedKpi === 'courts'
              ? `${overview?.totalVenues ?? 0} venues • ${overview?.totalCourts ?? 0} courts`
              : selectedKpi === 'hours'
                ? `Total booked: ${analytics?.totalBookedHours ?? 0} hours`
                : selectedKpi === 'revenue'
                  ? `Total verified revenue: ${analytics?.totalRevenueEgp ?? 0} EGP`
                  : `Fill rate: ${analytics?.openMatchFillRatePercent ?? 0}% • ${analytics?.activePlayers ?? 0} active players`
          }
          onClose={() => setSelectedKpi(null)}
        >
          {selectedKpi === 'courts' && (
            <div className="space-y-2 max-h-64 overflow-y-auto pr-1">
              {courts.length === 0 ? (
                <p className="text-xs text-muted-foreground">No courts loaded yet.</p>
              ) : (
                courts.map((c: any) => (
                  <div key={c.id} className="flex items-center justify-between rounded-xl border border-border/50 px-3.5 py-2 text-xs">
                    <span><strong>{c.name}</strong> ({c.venueName || c.place})</span>
                    <span className="text-emerald-600 dark:text-emerald-400 font-semibold">{c.sportType} • {c.price} EGP/hr</span>
                  </div>
                ))
              )}
              <div className="flex justify-end pt-2">
                <button
                  type="button"
                  onClick={() => {
                    setSelectedKpi(null);
                    setTab('courts');
                  }}
                  className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white px-4 py-1.5 text-xs font-semibold cursor-pointer"
                >
                  Open All Courts
                </button>
              </div>
            </div>
          )}

          {(selectedKpi === 'hours' || selectedKpi === 'revenue') && (
            <div className="space-y-2 max-h-64 overflow-y-auto pr-1">
              {(analytics?.courts ?? []).length === 0 ? (
                <p className="text-xs text-muted-foreground">No utilization records yet.</p>
              ) : (
                (analytics?.courts ?? []).map((c: any) => (
                  <div key={c.courtId} className="flex items-center justify-between rounded-xl border border-border/50 px-3.5 py-2 text-xs">
                    <span><strong>{c.venueName}</strong> — {c.courtName}</span>
                    <span className="text-emerald-600 dark:text-emerald-400 font-semibold">
                      {selectedKpi === 'hours'
                        ? `${c.bookedHours}h (${c.occupancyPercent}%)`
                        : `${c.revenueEgp} EGP`}
                    </span>
                  </div>
                ))
              )}
            </div>
          )}

          {selectedKpi === 'openMatches' && (
            <div className="space-y-3">
              <div className="grid grid-cols-2 gap-3 text-sm">
                <div className="rounded-xl border border-border/50 p-3">
                  <div className="text-xs text-muted-foreground">Active Open Matches</div>
                  <div className="text-lg font-bold text-emerald-600 dark:text-emerald-400">{openMatches.length}</div>
                </div>
                <div className="rounded-xl border border-border/50 p-3">
                  <div className="text-xs text-muted-foreground">Active Players</div>
                  <div className="text-lg font-bold">{analytics?.activePlayers ?? 0}</div>
                </div>
              </div>
              {role === 'SuperAdmin' && (
                <div className="flex justify-end">
                  <button
                    type="button"
                    onClick={() => {
                      setSelectedKpi(null);
                      setTab('templates');
                    }}
                    className="rounded-full bg-emerald-600 hover:bg-emerald-500 text-white px-4 py-1.5 text-xs font-semibold cursor-pointer"
                  >
                    Open Matches List
                  </button>
                </div>
              )}
            </div>
          )}
        </GlassModal>
      )}
    </div>
  );
};

const StatCard = React.memo(function StatCard({
  title,
  value,
  icon,
  pill,
  onClick,
}: {
  title: string;
  value: string;
  icon: React.ReactNode;
  pill: string;
  onClick?: () => void;
}) {
  return (
    <button
      type="button"
      data-slot="card"
      onClick={onClick}
      className="w-full text-left rounded-[20px] border border-white/60 dark:border-white/[0.09] p-5 card-hover-glow transition-all duration-150 group cursor-pointer"
    >
      <div className="flex items-center justify-between gap-2 pb-1.5">
        <p className="text-xs font-medium text-muted-foreground group-hover:text-emerald-600 dark:group-hover:text-emerald-400 transition-colors">
          {title}
        </p>
        <div className="p-1.5 bg-emerald-500/12 rounded-lg text-emerald-600 dark:text-emerald-400">
          {icon}
        </div>
      </div>
      <h2 className="text-2xl sm:text-[26px] font-bold tracking-tight tabular-nums text-foreground">
        {value}
      </h2>
      <div className="mt-2.5 flex items-center justify-between gap-2 min-h-[24px]">
        <span className="rounded-full bg-emerald-500/15 text-emerald-700 dark:text-emerald-400 px-2.5 py-0.5 text-[11px] font-semibold truncate">
          {pill}
        </span>
        <KpiSparkline seed={title} />
      </div>
    </button>
  );
});
