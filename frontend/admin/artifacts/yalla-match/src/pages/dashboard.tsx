import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Activity, Ban, CalendarDays, CheckCircle2, Clock, Download, FileText,
  Filter, Grid, Image as ImageIcon, MapPin, RotateCcw, Search, Undo2, Wallet,
} from 'lucide-react';
import {
  Area, AreaChart, Bar, BarChart, CartesianGrid, Cell, Line, LineChart,
  Pie, PieChart, ResponsiveContainer, Tooltip as RechartsTooltip, XAxis, YAxis,
} from 'recharts';
import { AppLayout } from '@/components/layout';
import { ChartModalWrapper } from '@/components/chart-modal';
import { StatCard } from '@/components/stat-card';
import { Avatar, AvatarFallback } from '@/components/ui/avatar';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Progress } from '@/components/ui/progress';
import { Skeleton } from '@/components/ui/skeleton';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Textarea } from '@/components/ui/textarea';
import { apiAdmin, apiGet, getValidToken, type ApiCourt, type ApiDashboardOverview, type ApiDashboardSummary, type ApiRefund, type ApiReservation } from '@/lib/yalla-api';
import { ScheduleRealtimeClient } from '@/lib/schedule-realtime';
import { useRbac } from '@/context/rbac-context';
import { downloadExcelReport, downloadPdfReport } from '@/lib/report-export';
import { ReservationDetailsDialog } from '@/components/reservation-details-dialog';

type Filters = { dateFrom: string; dateTo: string; court: string; status: string; payment: string; query: string };
type DialogReservation = { id: string; customer: string; court: string; date: string; time: string; status: string; amount: number };

const defaultFilters: Filters = { dateFrom: '', dateTo: '', court: 'all', status: 'all', payment: 'all', query: '' };

const statusLabel = (status: string) => ({
  AwaitingPaymentScreenshot: 'Awaiting payment',
  PendingPaymentVerification: 'Pending review',
  Confirmed: 'Confirmed',
  CheckedIn: 'Checked in',
  Rejected: 'Rejected',
  Cancelled: 'Cancelled',
}[status] ?? status);

const paymentLabel = (payment: string) => ({
  NotUploaded: 'Not uploaded',
  PendingVerification: 'Pending verification',
  Approved: 'Paid',
  Rejected: 'Rejected',
  Refunded: 'Refunded',
}[payment] ?? payment);

const isActiveReservation = (reservation: ApiReservation) => !['Cancelled', 'Rejected'].includes(reservation.status);
const duration = (reservation: ApiReservation) => Math.max(0, reservation.toHour - reservation.fromHour + 1);
const toDialogRows = (reservations: ApiReservation[]): DialogReservation[] => reservations.map(reservation => ({
  id: reservation.id.slice(0, 8),
  customer: reservation.customerName || 'Guest',
  court: reservation.courtName || 'Court',
  date: reservation.date,
  time: `${reservation.fromHour}:00 - ${reservation.toHour}:00`,
  status: statusLabel(reservation.status),
  amount: Number(reservation.price || 0),
}));

function applyFilters(filters: Filters, reservations: ApiReservation[]) {
  const q = filters.query.trim().toLowerCase();
  return reservations.filter(reservation => {
    if (filters.dateFrom && reservation.date < filters.dateFrom) return false;
    if (filters.dateTo && reservation.date > filters.dateTo) return false;
    if (filters.court !== 'all' && reservation.courtId !== filters.court) return false;
    if (filters.status !== 'all' && reservation.status !== filters.status) return false;
    if (filters.payment !== 'all' && reservation.paymentStatus !== filters.payment) return false;
    if (q) {
      const hay = `${reservation.id} ${reservation.customerName || ''} ${reservation.courtName || ''}`.toLowerCase();
      if (!hay.includes(q)) return false;
    }
    return true;
  });
}

function hasNotStarted(reservation: ApiReservation) {
  const start = new Date(`${reservation.date}T${String(reservation.fromHour).padStart(2, '0')}:00:00`);
  return !Number.isNaN(start.getTime()) && start > new Date();
}

export default function Dashboard() {
  const [draft, setDraft] = useState<Filters>(defaultFilters);
  const [applied, setApplied] = useState<Filters>(defaultFilters);
  const [reservations, setReservations] = useState<ApiReservation[]>([]);
  const [courts, setCourts] = useState<ApiCourt[]>([]);
  const [refunds, setRefunds] = useState<ApiRefund[]>([]);
  const [summary, setSummary] = useState<ApiDashboardSummary>({ activeCourts: 0, blockedSlots: 0 });
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [refundDialogOpen, setRefundDialogOpen] = useState(false);
  const [refundReservation, setRefundReservation] = useState<ApiReservation | null>(null);
  const [refundReason, setRefundReason] = useState('Refunded before the booking start time.');
  const [refundSaving, setRefundSaving] = useState(false);
  const [selectedReservation, setSelectedReservation] = useState<ApiReservation | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const overview = await apiGet<ApiDashboardOverview>('/dashboard/overview');
      setReservations(overview.reservations);
      setCourts(overview.courts);
      setSummary(overview.summary);
      setRefunds(overview.refunds);
      sessionStorage.setItem('yalla-pending-refund-requests', String(overview.pendingRefundRequestsCount));
      window.dispatchEvent(new CustomEvent('yalla-refund-request-count', { detail: overview.pendingRefundRequestsCount }));
    } catch {
      setError('Dashboard data could not be loaded from the API. Please refresh and sign in again if needed.');
    } finally {
      setLoading(false);
    }
  }, []);

  const { venues } = useRbac();

  useEffect(() => { void load(); }, [load]);

  useEffect(() => {
    const primaryVenueId = venues[0]?.venueId;
    if (!primaryVenueId) return;
    const todayDate = new Date().toISOString().slice(0, 10);
    const client = new ScheduleRealtimeClient(
      getValidToken,
      () => {
        void load();
      },
      () => {
        void load();
      }
    );
    client.subscribeVenue(primaryVenueId, todayDate);
    return () => client.dispose();
  }, [venues, load]);

  const filtered = useMemo(() => applyFilters(applied, reservations), [applied, reservations]);
  const dialogRows = useMemo(() => toDialogRows(filtered), [filtered]);
  const today = new Date().toISOString().slice(0, 10);
  const courtOptions = useMemo(() => [{ id: 'all', name: 'All courts' }, ...courts.map(court => ({ id: court.id, name: court.name }))], [courts]);
  const statusOptions = useMemo(() => [...new Set(reservations.map(reservation => reservation.status))], [reservations]);
  const paymentOptions = useMemo(() => [...new Set(reservations.map(reservation => reservation.paymentStatus))], [reservations]);

  const stats = useMemo(() => {
    const active = filtered.filter(isActiveReservation);
    const confirmedList = filtered.filter(reservation => reservation.status === 'Confirmed' || reservation.paymentStatus === 'Approved');
    return {
      total: confirmedList.length,
      confirmed: confirmedList.length,
      pending: filtered.filter(reservation => reservation.paymentStatus === 'PendingVerification').length,
      cancelled: filtered.filter(reservation => reservation.status === 'Cancelled').length,
      rejected: filtered.filter(reservation => reservation.paymentStatus === 'Rejected').length,
      revenue: filtered.filter(reservation => reservation.paymentStatus === 'Approved').reduce((sum, reservation) => sum + Number(reservation.price || 0), 0),
      hours: active.reduce((sum, reservation) => sum + duration(reservation), 0),
      todayBookings: confirmedList.filter(reservation => reservation.date === today).length,
    };
  }, [filtered, today]);

  const revenueSeries = useMemo(() => {
    const totals: Record<string, number> = {};
    filtered.filter(reservation => reservation.paymentStatus === 'Approved').forEach(reservation => {
      totals[reservation.date] = (totals[reservation.date] || 0) + Number(reservation.price || 0);
    });
    return Object.entries(totals).sort(([left], [right]) => left.localeCompare(right)).map(([name, revenue]) => ({ name, revenue }));
  }, [filtered]);

  const hoursSeries = useMemo(() => {
    const totals: Record<string, number> = {};
    filtered.filter(isActiveReservation).forEach(reservation => {
      totals[reservation.date] = (totals[reservation.date] || 0) + duration(reservation);
    });
    return Object.entries(totals).sort(([left], [right]) => left.localeCompare(right)).map(([name, hours]) => ({ name, hours }));
  }, [filtered]);

  const bookingsByCourt = useMemo(() => {
    const totals: Record<string, number> = {};
    filtered.forEach(reservation => {
      const court = reservation.courtName || 'Unknown court';
      totals[court] = (totals[court] || 0) + 1;
    });
    return Object.entries(totals).map(([name, value]) => ({ name, value })).sort((left, right) => right.value - left.value);
  }, [filtered]);

  const statusDistribution = useMemo(() => {
    const counts = { Confirmed: 0, Pending: 0, Cancelled: 0 };
    filtered.forEach(reservation => {
      if (reservation.status === 'Confirmed' || reservation.status === 'CheckedIn') counts.Confirmed++;
      else if (reservation.status === 'Cancelled' || reservation.status === 'Rejected') counts.Cancelled++;
      else counts.Pending++;
    });
    const palette: Array<{ name: string; value: number; fill: string; pillClass: string }> = [
      { name: 'Confirmed', value: counts.Confirmed, fill: '#22C55E', pillClass: 'border-emerald-500/35 bg-emerald-500/15 text-emerald-700 dark:text-emerald-300' },
      { name: 'Pending', value: counts.Pending, fill: '#F59E0B', pillClass: 'border-amber-500/35 bg-amber-500/15 text-amber-700 dark:text-amber-300' },
      { name: 'Cancelled', value: counts.Cancelled, fill: '#F43F5E', pillClass: 'border-rose-500/35 bg-rose-500/15 text-rose-700 dark:text-rose-300' },
    ].filter(item => item.value > 0);
    const total = palette.reduce((sum, item) => sum + item.value, 0) || 1;
    return palette.map(item => ({
      ...item,
      pct: Math.round((item.value / total) * 100),
    }));
  }, [filtered]);

  const pendingReviews = useMemo(() => reservations.filter(reservation =>
    Boolean(reservation.paymentScreenshotUrl) &&
    reservation.paymentStatus !== 'Approved' &&
    reservation.status !== 'Confirmed' &&
    reservation.status !== 'Cancelled' &&
    reservation.status !== 'Rejected'
  ), [reservations]);
  const refundableBookings = useMemo(() => reservations.filter(reservation =>
    reservation.status === 'Confirmed' && reservation.paymentStatus === 'Approved' && hasNotStarted(reservation),
  ), [reservations]);
  const topCourts = useMemo(() => bookingsByCourt.slice(0, 3), [bookingsByCourt]);
  const maxBookings = topCourts[0]?.value || 1;
  const activity = useMemo(() => [...reservations]
    .sort((left, right) => right.createdAtUtc.localeCompare(left.createdAtUtc))
    .slice(0, 5), [reservations]);

  const reviewPayment = async (reservation: ApiReservation, approved: boolean, customReason?: string) => {
    try {
      if (approved) {
        await apiAdmin(`/admin/reservations/${reservation.id}/approve-payment`, 'POST');
      } else {
        const reason = customReason ?? window.prompt('Reason for rejecting this payment?', 'Payment could not be verified.');
        if (reason === null) return;
        await apiAdmin(`/admin/reservations/${reservation.id}/reject-payment`, 'POST', { reason });
      }
      await load();
    } catch {
      setError('The payment review could not be saved.');
    }
  };

  const openRefundDialog = (reservation: ApiReservation) => {
    setRefundReservation(reservation);
    setRefundReason('Refunded before the booking start time.');
    setError('');
    setRefundDialogOpen(true);
  };

  const handleRefundSubmit = async () => {
    if (!refundReservation) return;
    setRefundSaving(true);
    setError('');
    try {
      await apiAdmin(`/admin/reservations/${refundReservation.id}/refund`, 'POST', { reason: refundReason });
      setRefundDialogOpen(false);
      setRefundReservation(null);
      await load();
    } catch (error) {
      setError(error instanceof Error ? error.message : 'The refund request could not be submitted.');
    } finally {
      setRefundSaving(false);
    }
  };

  const isFiltered = Object.values(applied).some(value => value !== '' && value !== 'all');

  return (
    <AppLayout>
      <div className="flex flex-col gap-5">
        {error && (
          <Card className="border-rose-500/35">
            <CardContent className="p-4 flex justify-between items-center gap-4 text-sm text-rose-500">
              <span>{error}</span>
              <Button size="sm" variant="outline" onClick={() => void load()}>Retry</Button>
            </CardContent>
          </Card>
        )}

        {/* 4 KPI Stat Cards Row */}
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          {loading ? (
            [0, 1, 2, 3].map(idx => <Skeleton key={idx} className="h-[118px] rounded-[20px] bg-card/40 border border-white/10" />)
          ) : (
            <>
              <StatCard
                delay={0}
                title="Total Bookings"
                value={stats.total.toLocaleString()}
                icon={<Grid className="w-4 h-4" />}
                pillText={`${stats.todayBookings} today · ${filtered.length} total`}
                pillTone="success"
                reservations={toDialogRows(filtered.filter(reservation => reservation.status === 'Confirmed' || reservation.paymentStatus === 'Approved'))}
                formula="Count of confirmed reservations after applied filters"
              />
              <StatCard
                delay={0.06}
                title="Pending Payments"
                value={stats.pending}
                icon={<Clock className="w-4 h-4" />}
                pillText={stats.pending > 0 ? 'Needs review' : 'All caught up'}
                pillTone={stats.pending > 0 ? 'warning' : 'success'}
                reservations={toDialogRows(filtered.filter(reservation => reservation.paymentStatus === 'PendingVerification'))}
                formula="Reservations with paymentStatus === 'PendingVerification'"
              />
              <StatCard
                delay={0.12}
                title="Total Revenue"
                value={`EGP ${stats.revenue.toLocaleString()}`}
                icon={<Wallet className="w-4 h-4" />}
                pillText="Approved paid"
                pillTone="success"
                reservations={toDialogRows(filtered.filter(reservation => reservation.paymentStatus === 'Approved'))}
                formula="Sum(price) for reservations where paymentStatus === 'Approved'"
              />
              <StatCard
                delay={0.18}
                title="Available Courts"
                value={summary.activeCourts || courts.length}
                icon={<MapPin className="w-4 h-4" />}
                pillText="Open now"
                pillTone="secondary"
                courts={courts}
                formula="Number of active courts available in the system"
              />
            </>
          )}
        </div>

        {/* Sleek Unified Glass Filter & Export Capsule */}
        <Card className="text-card-foreground">
          <CardContent className="p-2.5 flex flex-wrap items-center gap-2">
            <Input
              type="date"
              aria-label="Date from"
              className="w-[145px] h-9 text-xs rounded-xl"
              value={draft.dateFrom}
              onChange={event => {
                const next = { ...draft, dateFrom: event.target.value };
                setDraft(next);
                setApplied(next);
              }}
            />
            <span className="text-muted-foreground text-xs">–</span>
            <Input
              type="date"
              aria-label="Date to"
              className="w-[145px] h-9 text-xs rounded-xl"
              value={draft.dateTo}
              onChange={event => {
                const next = { ...draft, dateTo: event.target.value };
                setDraft(next);
                setApplied(next);
              }}
            />
            <Select
              value={draft.court}
              onValueChange={court => {
                const next = { ...draft, court };
                setDraft(next);
                setApplied(next);
              }}
            >
              <SelectTrigger className="w-[155px] h-9 text-xs rounded-xl"><SelectValue placeholder="All courts" /></SelectTrigger>
              <SelectContent>{courtOptions.map(court => <SelectItem key={court.id} value={court.id}>{court.name}</SelectItem>)}</SelectContent>
            </Select>
            <Select
              value={draft.status}
              onValueChange={status => {
                const next = { ...draft, status };
                setDraft(next);
                setApplied(next);
              }}
            >
              <SelectTrigger className="w-[145px] h-9 text-xs rounded-xl"><SelectValue placeholder="Booking status" /></SelectTrigger>
              <SelectContent><SelectItem value="all">All statuses</SelectItem>{statusOptions.map(status => <SelectItem key={status} value={status}>{statusLabel(status)}</SelectItem>)}</SelectContent>
            </Select>
            <Select
              value={draft.payment}
              onValueChange={payment => {
                const next = { ...draft, payment };
                setDraft(next);
                setApplied(next);
              }}
            >
              <SelectTrigger className="w-[145px] h-9 text-xs rounded-xl"><SelectValue placeholder="Payment status" /></SelectTrigger>
              <SelectContent><SelectItem value="all">All payments</SelectItem>{paymentOptions.map(payment => <SelectItem key={payment} value={payment}>{paymentLabel(payment)}</SelectItem>)}</SelectContent>
            </Select>
            <div className="relative flex-1 min-w-[160px]">
              <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-muted-foreground" />
              <Input
                placeholder="Search…"
                className="pl-8 h-9 text-xs rounded-xl"
                value={draft.query}
                onChange={e => {
                  const next = { ...draft, query: e.target.value };
                  setDraft(next);
                  setApplied(next);
                }}
              />
            </div>
            {isFiltered && <Badge variant="secondary" className="text-[11px]">{filtered.length} matched</Badge>}
            <Button size="sm" variant="outline" className="h-9 rounded-xl px-3.5" onClick={() => { setDraft(defaultFilters); setApplied(defaultFilters); }}>
              Reset
            </Button>
            <Button size="sm" variant="default" className="h-9 rounded-xl px-4" onClick={() => downloadExcelReport(filtered)} disabled={loading}>
              <FileText className="mr-1.5 w-3.5 h-3.5" /> Excel
            </Button>
            <Button size="sm" variant="outline" className="h-9 rounded-xl px-3.5" onClick={() => downloadPdfReport(filtered)} disabled={loading}>
              <Download className="mr-1.5 w-3.5 h-3.5" /> PDF
            </Button>
          </CardContent>
        </Card>

        {/* Charts Grid */}
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-5">
          <Card className="lg:col-span-7">
            <CardHeader className="pb-2">
              <CardTitle className="text-base font-semibold">Revenue Over Time</CardTitle>
              <CardDescription className="text-xs">Paid reservations only</CardDescription>
            </CardHeader>
            <CardContent>
              {loading ? (
                <Skeleton className="h-[260px] w-full rounded-xl bg-muted/30" />
              ) : (
                <ChartModalWrapper title="Revenue details" reservations={dialogRows}>
                  <div className="h-[260px] w-full">
                    {revenueSeries.length === 0 ? (
                      <EmptyChart />
                    ) : (
                      <ResponsiveContainer width="100%" height="100%">
                        <AreaChart data={revenueSeries}>
                          <defs>
                            <linearGradient id="revenue" x1="0" y1="0" x2="0" y2="1">
                              <stop offset="5%" stopColor="#2EE87A" stopOpacity={0.34} />
                              <stop offset="95%" stopColor="#2EE87A" stopOpacity={0} />
                            </linearGradient>
                          </defs>
                          <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="rgba(255,255,255,0.06)" />
                          <XAxis dataKey="name" tick={{ fill: 'hsl(var(--muted-foreground))', fontSize: 11 }} axisLine={false} tickLine={false} />
                          <YAxis tick={{ fill: 'hsl(var(--muted-foreground))', fontSize: 11 }} axisLine={false} tickLine={false} tickFormatter={(value: number) => (Number(value) === 0 ? '' : `EGP ${value}`)} />
                          <RechartsTooltip
                            contentStyle={{ background: 'rgba(10, 18, 13, 0.88)', border: '1px solid rgba(255,255,255,0.12)', borderRadius: '12px', color: '#fff' }}
                            formatter={(value: number) => (Number(value) === 0 ? ['', 'Revenue'] : [`EGP ${value.toLocaleString()}`, 'Revenue'])}
                          />
                          <Area type="monotone" dataKey="revenue" stroke="#2EE87A" strokeWidth={2.5} fill="url(#revenue)" />
                        </AreaChart>
                      </ResponsiveContainer>
                    )}
                  </div>
                </ChartModalWrapper>
              )}
            </CardContent>
          </Card>

          <Card className="lg:col-span-5">
            <CardHeader className="pb-2">
              <CardTitle className="text-base font-semibold">Reservation Distribution</CardTitle>
              <CardDescription className="text-xs">Current filtered status breakdown</CardDescription>
            </CardHeader>
            <CardContent className="flex flex-col sm:flex-row items-center gap-4">
              {loading ? (
                <Skeleton className="h-[260px] w-full rounded-xl bg-muted/30" />
              ) : (
                <>
                  <div className="flex-1 w-full">
                    <ChartModalWrapper title="Status distribution" reservations={dialogRows}>
                      <div className="h-[230px]">
                        {statusDistribution.length === 0 ? (
                          <EmptyChart />
                        ) : (
                          <ResponsiveContainer width="100%" height="100%">
                            <PieChart>
                              <Pie data={statusDistribution} dataKey="value" nameKey="name" cx="50%" cy="50%" innerRadius={52} outerRadius={84} paddingAngle={3} stroke="none">
                                {statusDistribution.map(entry => <Cell key={entry.name} fill={entry.fill} />)}
                              </Pie>
                              <RechartsTooltip contentStyle={{ background: 'rgba(10, 18, 13, 0.88)', border: '1px solid rgba(255,255,255,0.12)', borderRadius: '12px', color: '#fff' }} />
                            </PieChart>
                          </ResponsiveContainer>
                        )}
                      </div>
                    </ChartModalWrapper>
                  </div>
                  <div className="flex sm:flex-col flex-wrap justify-center gap-2 pr-2">
                    {statusDistribution.map(entry => (
                      <div key={entry.name} className={`inline-flex items-center gap-2 rounded-full border px-3 py-1 text-xs font-medium backdrop-blur-md ${entry.pillClass}`}>
                        <span>{entry.name} {entry.pct}%</span>
                      </div>
                    ))}
                  </div>
                </>
              )}
            </CardContent>
          </Card>
        </div>

        {/* Bottom 2-Column Operations Cards */}
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
          <Card>
            <CardHeader className="pb-3 border-b border-border/40 dark:border-white/[0.06]">
              <div className="flex items-center justify-between gap-2">
                <CardTitle className="text-base font-semibold">Quick Payment Review</CardTitle>
                <Button size="sm" variant="outline" className="h-7 rounded-full text-xs" asChild>
                  <a href="/reservations?receipt=only">Review all →</a>
                </Button>
              </div>
            </CardHeader>
            <CardContent className="p-0">
              {pendingReviews.length === 0 ? (
                <EmptyState message="No payments need review." />
              ) : (
                <div className="divide-y divide-border/40 dark:divide-white/[0.06]">
                  {pendingReviews.slice(0, 4).map(reservation => (
                    <div
                      key={reservation.id}
                      className="px-5 py-3.5 flex items-center justify-between gap-3 hover:bg-primary/[0.04] dark:hover:bg-white/[0.04] transition-colors cursor-pointer"
                      onClick={() => setSelectedReservation(reservation)}
                    >
                      <div className="min-w-0">
                        <p className="text-sm font-medium text-foreground truncate">
                          {reservation.customerName || 'Guest'} · EGP {Number(reservation.price).toLocaleString()}
                        </p>
                        <p className="text-xs text-muted-foreground truncate mt-0.5">
                          {reservation.courtName || 'Court'} · {reservation.date} · {reservation.fromHour}:00
                        </p>
                      </div>
                      <Badge variant="warning" className="shrink-0 text-[11px]">
                        {reservation.paymentStatus}
                      </Badge>
                    </div>
                  ))}
                </div>
              )}
            </CardContent>
          </Card>

          <Card>
            <CardHeader className="pb-3 border-b border-border/40 dark:border-white/[0.06]">
              <CardTitle className="text-base font-semibold">Refundable Reservations</CardTitle>
            </CardHeader>
            <CardContent className="p-0">
              {refundableBookings.length === 0 ? (
                <EmptyState message="No refundable reservations available." />
              ) : (
                <div className="divide-y divide-border/40 dark:divide-white/[0.06]">
                  {refundableBookings.slice(0, 4).map(reservation => (
                    <div key={reservation.id} className="px-5 py-3.5 flex items-center justify-between gap-3">
                      <div className="min-w-0">
                        <p className="text-sm font-medium text-foreground truncate">
                          #{reservation.id.slice(0, 6).toUpperCase()} · {reservation.customerName || 'Guest'}
                        </p>
                        <p className="text-xs text-muted-foreground truncate mt-0.5">
                          {reservation.courtName || 'Court'} · {reservation.date} · EGP {Number(reservation.price).toLocaleString()}
                        </p>
                      </div>
                      <Button size="sm" variant="outline" className="h-8 rounded-full px-4 text-xs shrink-0" onClick={() => openRefundDialog(reservation)}>
                        Refund
                      </Button>
                    </div>
                  ))}
                </div>
              )}
            </CardContent>
          </Card>
        </div>

        <Dialog open={refundDialogOpen} onOpenChange={setRefundDialogOpen}>
          <DialogContent>
            <DialogHeader>
              <DialogTitle>Request refund</DialogTitle>
              <DialogDescription>Record a refund request for the selected reservation.</DialogDescription>
            </DialogHeader>
            <div className="space-y-4">
              <div className="rounded-xl border border-border/60 dark:border-white/10 p-4 bg-muted/40 dark:bg-white/[0.03]">
                <p className="text-sm font-semibold">{refundReservation?.customerName || 'Guest'}</p>
                <p className="text-xs text-muted-foreground">{refundReservation?.courtName || 'Court'} • {refundReservation?.date} • {refundReservation?.fromHour}:00 - {refundReservation?.toHour}:00</p>
                <p className="text-sm mt-2">Amount: EGP {refundReservation ? Number(refundReservation.price).toLocaleString() : ''}</p>
              </div>
              <div>
                <label className="text-sm font-medium mb-2 block">Refund reason</label>
                <Textarea value={refundReason} onChange={e => setRefundReason(e.target.value)} />
              </div>
            </div>
            <DialogFooter className="gap-2 sm:justify-end">
              <Button type="button" variant="outline" onClick={() => setRefundDialogOpen(false)} disabled={refundSaving}>Cancel</Button>
              <Button type="button" variant="default" onClick={handleRefundSubmit} disabled={refundSaving}>
                {refundSaving ? 'Submitting…' : 'Submit refund request'}
              </Button>
            </DialogFooter>
          </DialogContent>
        </Dialog>

        <ReservationDetailsDialog
          reservation={selectedReservation}
          open={Boolean(selectedReservation)}
          onOpenChange={(open) => !open && setSelectedReservation(null)}
          onApprove={(res) => reviewPayment(res, true)}
          onReject={(res, reason) => reviewPayment(res, false, reason)}
        />
      </div>
    </AppLayout>
  );
}

function EmptyChart() { return <div className="h-full flex items-center justify-center text-sm text-muted-foreground">No data for the current filters.</div>; }
function EmptyState({ message }: { message: string }) { return <p className="py-8 text-center text-sm text-muted-foreground">{message}</p>; }
