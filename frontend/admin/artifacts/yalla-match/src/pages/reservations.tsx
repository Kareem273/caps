import { type FormEvent, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Avatar, AvatarFallback } from '@/components/ui/avatar';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { CalendarDays, Download, Lock, LockOpen, Plus, Search, X, Check, Image as ImageIcon } from 'lucide-react';
import { apiAdmin, apiGet, getValidToken, type ApiCourt, type ApiReservation } from '@/lib/yalla-api';
import { ScheduleRealtimeClient, type SlotStatusChangedEvent } from '@/lib/schedule-realtime';
import { downloadExcelReport } from '@/lib/report-export';
import { PageMotion } from '@/components/page-motion';
import { ReservationDetailsDialog } from '@/components/reservation-details-dialog';

type Slot = {
  hour: number;
  status: 'Available' | 'Held' | 'Blocked' | 'Booked';
  reservationId?: string;
  blockId?: string;
  expired?: boolean;
  scheduleVersion?: number;
};
type OfflineBooking = { customerName: string; customerPhone: string; fromHour: string; toHour: string };

const today = () => new Date().toISOString().slice(0, 10);
const formatHour = (hour: number) => `${hour % 12 || 12}:00 ${hour >= 12 ? 'PM' : 'AM'}`;
const hours = Array.from({ length: 24 }, (_, hour) => hour);
const emptyBooking: OfflineBooking = { customerName: '', customerPhone: '', fromHour: '18', toHour: '18' };

export default function Reservations() {
  const queryParams = new URLSearchParams(window.location.search);
  const requestedCourt = queryParams.get('court') || '';
  const requestedReceipt = queryParams.get('receipt') === 'only' || queryParams.get('hasReceipt') === 'true';
  const [search, setSearch] = useState('');
  const [filterDate, setFilterDate] = useState('');
  const [courtFilter, setCourtFilter] = useState('all');
  const [status, setStatus] = useState('all');
  const [payment, setPayment] = useState(queryParams.get('payment') || 'all');
  const [onlyWithReceipt, setOnlyWithReceipt] = useState(requestedReceipt);
  const [courts, setCourts] = useState<ApiCourt[]>([]);
  const [reservations, setReservations] = useState<ApiReservation[]>([]);
  const [scheduleCourtId, setScheduleCourtId] = useState(requestedCourt);
  const [scheduleDate, setScheduleDate] = useState(today());
  const [slots, setSlots] = useState<Slot[]>([]);
  const [blockReason, setBlockReason] = useState('');
  const [slotAction, setSlotAction] = useState<'book' | 'block'>('book');
  const [offlineOpen, setOfflineOpen] = useState(false);
  const [booking, setBooking] = useState<OfflineBooking>(emptyBooking);
  const [selectedReservation, setSelectedReservation] = useState<ApiReservation | null>(null);
  const [error, setError] = useState('');
  const [saving, setSaving] = useState(false);
  const [loading, setLoading] = useState(true);
  const [liveConnected, setLiveConnected] = useState(false);
  const realtimeRef = useRef<ScheduleRealtimeClient | null>(null);

  const loadData = useCallback(async () => {
    setError('');
    setLoading(true);
    try {
      const [courtData, reservationData] = await Promise.all([
        apiGet<ApiCourt[]>('/courts?mine=true'),
        apiGet<ApiReservation[]>('/reservations'),
      ]);
      setCourts(courtData);
      setReservations(reservationData);
      setScheduleCourtId(current => current || courtData[0]?.id || '');
    } catch {
      setError('Could not load reservations and courts from the API.');
    } finally {
      setLoading(false);
    }
  }, []);

  const reviewPayment = async (reservation: ApiReservation, approved: boolean, customReason?: string) => {
    try {
      if (approved) {
        await apiAdmin(`/admin/reservations/${reservation.id}/approve-payment`, 'POST');
      } else {
        const reason = customReason ?? window.prompt('Reason for rejecting this payment?', 'Payment could not be verified.');
        if (reason === null) return;
        await apiAdmin(`/admin/reservations/${reservation.id}/reject-payment`, 'POST', { reason });
      }
      await loadData();
    } catch {
      setError('The payment review could not be saved.');
    }
  };

  const loadSlots = useCallback(async () => {
    if (!scheduleCourtId) {
      setSlots([]);
      return;
    }
    try {
      const data = await apiGet<Slot[]>(`/courts/${scheduleCourtId}/slots?date=${scheduleDate}`);
      setSlots(data);
      const version = data[0]?.scheduleVersion;
      if (typeof version === 'number') {
        realtimeRef.current?.seedVersion(scheduleCourtId, scheduleDate, version);
      }
    } catch {
      setError('Could not load the selected court schedule.');
    }
  }, [scheduleCourtId, scheduleDate]);

  useEffect(() => { void loadData(); }, [loadData]);
  useEffect(() => { void loadSlots(); }, [loadSlots]);

  useEffect(() => {
    const client = new ScheduleRealtimeClient(
      getValidToken,
      (event: SlotStatusChangedEvent) => {
        setSlots(current =>
          current.map(slot =>
            slot.hour >= event.fromHour && slot.hour <= event.toHour
              ? { ...slot, status: event.status, scheduleVersion: event.scheduleVersion }
              : slot
          )
        );
        void loadData();
      },
      () => {
        void loadSlots();
        void loadData();
      },
      setLiveConnected
    );
    realtimeRef.current = client;
    return () => {
      client.dispose();
      realtimeRef.current = null;
    };
  }, [loadData, loadSlots]);

  useEffect(() => {
    if (scheduleCourtId && scheduleDate) {
      realtimeRef.current?.subscribeCourt(scheduleCourtId, scheduleDate);
    }
  }, [scheduleCourtId, scheduleDate]);

  const filtered = useMemo(() => {
    const query = search.toLowerCase();
    return reservations.filter(reservation => {
      if (query && !reservation.id.toLowerCase().includes(query) && !(reservation.customerName || '').toLowerCase().includes(query) && !(reservation.courtName || '').toLowerCase().includes(query)) return false;
      if (filterDate && reservation.date !== filterDate) return false;
      if (courtFilter !== 'all' && reservation.courtId !== courtFilter) return false;
      if (status !== 'all' && reservation.status !== status) return false;
      if (onlyWithReceipt && !reservation.paymentScreenshotUrl) return false;
      if (payment === 'has_receipt') {
        if (!reservation.paymentScreenshotUrl) return false;
      } else if (payment !== 'all' && reservation.paymentStatus !== payment) {
        return false;
      }
      return true;
    });
  }, [search, filterDate, courtFilter, status, payment, onlyWithReceipt, reservations]);

  const statusOptions = useMemo(() => [...new Set(reservations.map(reservation => reservation.status))], [reservations]);
  const paymentOptions = useMemo(() => [...new Set(reservations.map(reservation => reservation.paymentStatus))], [reservations]);
  const selectedCourt = courts.find(court => court.id === scheduleCourtId);
  const isFiltered = Boolean(search || filterDate || courtFilter !== 'all' || status !== 'all' || payment !== 'all' || onlyWithReceipt);

  const resetFilters = () => { setSearch(''); setFilterDate(''); setCourtFilter('all'); setStatus('all'); setPayment('all'); setOnlyWithReceipt(false); };

  const blockOrUnblock = async (slot: Slot) => {
    if (!scheduleCourtId || slot.status === 'Booked') return;
    try {
      if (slot.status === 'Blocked') {
        await apiAdmin(`/admin/courts/${scheduleCourtId}/slots/block?date=${scheduleDate}&hour=${slot.hour}`, 'DELETE');
      } else {
        await apiAdmin(`/admin/courts/${scheduleCourtId}/slots/block`, 'POST', { date: scheduleDate, fromHour: slot.hour, toHour: slot.hour, reason: blockReason || null });
      }
      setBlockReason('');
      await loadSlots();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'The slot could not be updated.');
    }
  };

  const openOfflineBooking = (hour?: number) => {
    if (!scheduleCourtId) {
      setError('Select a court before creating an offline booking.');
      return;
    }
    const selectedHour = hour ?? 18;
    setBooking({ customerName: '', customerPhone: '', fromHour: String(selectedHour), toHour: String(selectedHour) });
    setOfflineOpen(true);
  };

  const createOfflineBooking = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!scheduleCourtId) return;
    const fromHour = Number(booking.fromHour);
    const toHour = Number(booking.toHour);
    if (!booking.customerPhone.trim()) {
      setError('Customer phone is required for offline bookings.');
      return;
    }
    if (!Number.isInteger(fromHour) || !Number.isInteger(toHour) || toHour < fromHour) {
      setError('Choose a valid start and end hour.');
      return;
    }
    setSaving(true);
    setError('');
    try {
      await apiAdmin('/admin/reservations/offline', 'POST', {
        courtId: scheduleCourtId,
        date: scheduleDate,
        fromHour,
        toHour,
        customerName: booking.customerName.trim() || null,
        customerPhone: booking.customerPhone.trim() || null,
      });
      setOfflineOpen(false);
      await Promise.all([loadData(), loadSlots()]);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not save the offline booking.');
    } finally {
      setSaving(false);
    }
  };

  return <AppLayout><PageMotion loading={loading}><div className="flex flex-col gap-5">
    <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
      <div>
        <h1 className="text-2xl sm:text-3xl font-bold tracking-tight text-foreground">Reservations &amp; Live Schedule</h1>
      </div>
      <div className="flex flex-wrap items-center gap-2.5">
        <Badge variant={liveConnected ? 'success' : 'secondary'} className="h-9 px-3.5 text-xs gap-1.5">
          <span className={`h-2 w-2 rounded-full ${liveConnected ? 'bg-emerald-400 shadow-[0_0_8px_#4ade80]' : 'bg-amber-400'}`} />
          {liveConnected ? 'Live SignalR connected' : 'REST Sync'}
        </Badge>
        <Button variant="outline" size="sm" className="h-9 rounded-full px-3.5" onClick={() => downloadExcelReport(filtered)}>
          <Download className="mr-1.5 w-3.5 h-3.5" /> Excel
        </Button>
        <Button variant="default" size="sm" className="h-9 rounded-full px-4" onClick={() => openOfflineBooking()}>
          Walk-in Booking
        </Button>
      </div>
    </div>
    {error && <p className="text-sm text-rose-500">{error}</p>}

    {/* Reservations Table Card */}
    <Card>
      <CardHeader className="border-b border-border/40 dark:border-white/[0.06] py-3 px-4">
        <div className="flex flex-wrap items-center gap-2">
          <div className="relative flex-1 min-w-[180px]">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-muted-foreground" />
            <Input placeholder="Search ID, customer, court..." className="pl-8 h-8 text-xs rounded-xl" value={search} onChange={event => setSearch(event.target.value)} />
          </div>
          <Input type="date" className="w-auto h-8 text-xs rounded-xl" value={filterDate} onChange={event => setFilterDate(event.target.value)} />
          <Select value={courtFilter} onValueChange={setCourtFilter}><SelectTrigger className="w-[140px] h-8 text-xs rounded-xl"><SelectValue placeholder="Court" /></SelectTrigger><SelectContent><SelectItem value="all">All courts</SelectItem>{courts.map(court => <SelectItem key={court.id} value={court.id}>{court.name}</SelectItem>)}</SelectContent></Select>
          <Select value={status} onValueChange={setStatus}><SelectTrigger className="w-[130px] h-8 text-xs rounded-xl"><SelectValue placeholder="Status" /></SelectTrigger><SelectContent><SelectItem value="all">All statuses</SelectItem>{statusOptions.map(value => <SelectItem key={value} value={value}>{value}</SelectItem>)}</SelectContent></Select>
          <Select value={payment} onValueChange={setPayment}><SelectTrigger className="w-[140px] h-8 text-xs rounded-xl"><SelectValue placeholder="Payment" /></SelectTrigger><SelectContent><SelectItem value="all">All payments</SelectItem><SelectItem value="has_receipt">Has Receipt</SelectItem>{paymentOptions.map(value => <SelectItem key={value} value={value}>{value}</SelectItem>)}</SelectContent></Select>
          <Button size="sm" variant={onlyWithReceipt ? 'default' : 'outline'} className="h-8 rounded-full px-3 text-xs gap-1" onClick={() => setOnlyWithReceipt(!onlyWithReceipt)}>
            <ImageIcon className="w-3.5 h-3.5" />{onlyWithReceipt ? 'With Receipt' : 'Receipts'}
          </Button>
          {isFiltered && <Button size="sm" variant="outline" className="h-8 rounded-full px-3 text-xs gap-1" onClick={resetFilters}><X className="w-3 h-3" />Clear</Button>}
        </div>
      </CardHeader>
      <CardContent className="p-0">
        {filtered.length === 0 ? (
          <div className="py-14 text-center text-muted-foreground text-sm">No reservations match your filters.</div>
        ) : (
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead className="text-[11px] uppercase tracking-wider">ID</TableHead>
                <TableHead className="text-[11px] uppercase tracking-wider">Customer</TableHead>
                <TableHead className="text-[11px] uppercase tracking-wider">Court</TableHead>
                <TableHead className="text-[11px] uppercase tracking-wider">Slot</TableHead>
                <TableHead className="text-[11px] uppercase tracking-wider">Price</TableHead>
                <TableHead className="text-[11px] uppercase tracking-wider">Status</TableHead>
                <TableHead className="text-[11px] uppercase tracking-wider">Payment</TableHead>
                <TableHead className="text-right text-[11px] uppercase tracking-wider">Action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {filtered.map(reservation => (
                <TableRow
                  key={reservation.id}
                  className="cursor-pointer transition-colors border-l-2 border-l-transparent hover:border-l-emerald-500 hover:bg-emerald-500/[0.06]"
                  onClick={() => setSelectedReservation(reservation)}
                >
                  <TableCell className="font-mono text-xs text-muted-foreground whitespace-nowrap">
                    #{reservation.id.slice(0, 6).toUpperCase()}
                  </TableCell>
                  <TableCell className="font-medium whitespace-nowrap">
                    <div className="flex items-center gap-2.5">
                      <Avatar className="w-7 h-7 border border-emerald-500/25">
                        <AvatarFallback className="text-[11px] font-bold bg-emerald-500/18 text-emerald-700 dark:text-emerald-300">
                          {(reservation.customerName || 'G').trim().slice(0, 1).toUpperCase()}
                        </AvatarFallback>
                      </Avatar>
                      <span>{reservation.customerName || 'Guest'}</span>
                    </div>
                  </TableCell>
                  <TableCell className="max-w-[190px] truncate">{reservation.courtName || 'Court'}</TableCell>
                  <TableCell className="text-xs text-muted-foreground whitespace-nowrap">
                    {reservation.date} · {String(reservation.fromHour).padStart(2, '0')}:00–{String(reservation.toHour + 1).padStart(2, '0')}:00
                  </TableCell>
                  <TableCell className="font-medium whitespace-nowrap">EGP {reservation.price}</TableCell>
                  <TableCell>
                    <Badge variant={reservation.status === 'Confirmed' ? 'success' : reservation.status === 'Cancelled' || reservation.status === 'Rejected' ? 'destructive' : reservation.status === 'CheckedIn' ? 'secondary' : 'warning'}>
                      {reservation.status}
                    </Badge>
                  </TableCell>
                  <TableCell>
                    <Badge variant={reservation.paymentStatus === 'Approved' ? 'success' : reservation.paymentStatus === 'Rejected' || reservation.paymentStatus === 'Refunded' ? 'destructive' : 'warning'}>
                      {reservation.paymentStatus}
                    </Badge>
                  </TableCell>
                  <TableCell className="text-right whitespace-nowrap">
                    {reservation.paymentStatus === 'PendingVerification' ? (
                      <div className="flex items-center justify-end gap-1.5">
                        {reservation.paymentScreenshotUrl && (
                          <Button size="sm" variant="outline" className="h-7 px-2.5 text-xs" onClick={(e) => { e.stopPropagation(); setSelectedReservation(reservation); }}>
                            <ImageIcon className="w-3 h-3 mr-1" />Receipt
                          </Button>
                        )}
                        <Button size="sm" variant="default" className="h-7 px-2.5 text-xs" onClick={(e) => { e.stopPropagation(); void reviewPayment(reservation, true); }}>
                          <Check className="w-3 h-3 mr-1" />Approve
                        </Button>
                        <Button size="sm" variant="destructive" className="h-7 px-2.5 text-xs" onClick={(e) => { e.stopPropagation(); void reviewPayment(reservation, false); }}>
                          <X className="w-3 h-3 mr-1" />Reject
                        </Button>
                      </div>
                    ) : reservation.paymentStatus === 'Approved' ? (
                      <div className="flex items-center justify-end gap-1.5">
                        {reservation.paymentScreenshotUrl && (
                          <Button size="sm" variant="outline" className="h-7 px-2 text-xs" onClick={(e) => { e.stopPropagation(); setSelectedReservation(reservation); }} title="View Receipt">
                            <ImageIcon className="w-3.5 h-3.5" />
                          </Button>
                        )}
                        <span className="text-xs text-emerald-500 font-medium">Approved ✓</span>
                      </div>
                    ) : reservation.paymentStatus === 'Rejected' ? (
                      <span className="text-xs text-rose-400 font-medium">Rejected ✗</span>
                    ) : (
                      <span className="text-xs text-muted-foreground">—</span>
                    )}
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        )}
      </CardContent>
    </Card>

    {/* Hourly Slots · Today Card */}
    <Card>
      <CardHeader className="border-b border-border/40 dark:border-white/[0.06] py-3.5">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-3">
          <div>
            <CardTitle className="flex items-center gap-2 text-base font-semibold">
              <CalendarDays className="w-4 h-4 text-emerald-500" />
              Hourly Slots · {scheduleDate === today() ? 'Today' : scheduleDate}
            </CardTitle>
            {selectedCourt && <p className="text-xs text-muted-foreground mt-0.5">{selectedCourt.name}</p>}
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <Select value={scheduleCourtId} onValueChange={setScheduleCourtId}>
              <SelectTrigger className="w-[180px] h-8 text-xs rounded-xl"><SelectValue placeholder="Select court" /></SelectTrigger>
              <SelectContent>{courts.map(court => <SelectItem key={court.id} value={court.id}>{court.name}</SelectItem>)}</SelectContent>
            </Select>
            <Input className="w-auto h-8 text-xs rounded-xl" type="date" value={scheduleDate} onChange={event => setScheduleDate(event.target.value)} />
            <Input className="w-[150px] h-8 text-xs rounded-xl" value={blockReason} onChange={event => setBlockReason(event.target.value)} placeholder="Block reason..." />
            <Button size="sm" variant={slotAction === 'book' ? 'default' : 'outline'} className="h-8 text-xs" onClick={() => setSlotAction('book')}>
              <Plus className="w-3 h-3 mr-1" />Book
            </Button>
            <Button size="sm" variant={slotAction === 'block' ? 'destructive' : 'outline'} className="h-8 text-xs" onClick={() => setSlotAction('block')}>
              <Lock className="w-3 h-3 mr-1" />Block
            </Button>
          </div>
        </div>
      </CardHeader>
      <CardContent className="p-4 space-y-3">
        <div className="grid grid-cols-4 sm:grid-cols-6 lg:grid-cols-8 gap-2.5">
          {slots.map(slot => {
            const locked = slot.status === 'Booked' || slot.status === 'Held';
            return (
              <button
                key={slot.hour}
                disabled={locked}
                onClick={() => slot.status === 'Available' ? (slotAction === 'book' ? openOfflineBooking(slot.hour) : void blockOrUnblock(slot)) : void blockOrUnblock(slot)}
                title={slot.status === 'Blocked' ? 'Click to unblock' : slot.status === 'Available' ? (slotAction === 'book' ? 'Click to book offline' : 'Click to block') : slot.status}
                className={`rounded-xl border px-3 py-2 text-center transition-all ${
                  slot.status === 'Available'
                    ? 'bg-emerald-500/15 text-emerald-700 dark:text-emerald-300 border-emerald-500/35 hover:bg-emerald-500/25 cursor-pointer'
                    : slot.status === 'Blocked'
                    ? 'bg-rose-500/15 text-rose-700 dark:text-rose-300 border-rose-500/35 hover:bg-rose-500/25 cursor-pointer'
                    : slot.status === 'Held'
                    ? 'bg-amber-500/15 text-amber-700 dark:text-amber-300 border-amber-500/35 cursor-not-allowed'
                    : 'bg-muted/40 dark:bg-white/[0.04] text-muted-foreground border-border/40 dark:border-white/[0.08] cursor-not-allowed'
                }`}
              >
                <span className="block text-xs font-semibold">{String(slot.hour).padStart(2, '0')}:00</span>
                <span className="block text-[10px] opacity-80 mt-0.5">
                  {slot.status === 'Booked' ? 'Booked' : slot.status === 'Held' ? 'Held' : slot.status === 'Blocked' ? 'Blocked' : formatHour(slot.hour).split(' ')[1]}
                </span>
              </button>
            );
          })}
        </div>
        <div className="flex flex-wrap items-center gap-4 pt-1 text-xs text-muted-foreground">
          <span className="flex items-center gap-1.5"><i className="h-2.5 w-2.5 rounded-full bg-emerald-500" />Available</span>
          <span className="flex items-center gap-1.5"><i className="h-2.5 w-2.5 rounded-full bg-amber-500" />Held (10m)</span>
          <span className="flex items-center gap-1.5"><i className="h-2.5 w-2.5 rounded-full bg-rose-500" />Blocked</span>
          <span className="flex items-center gap-1.5"><i className="h-2.5 w-2.5 rounded-full bg-muted-foreground" />Booked</span>
        </div>
      </CardContent>
    </Card>

    <Dialog open={offlineOpen} onOpenChange={setOfflineOpen}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Offline booking</DialogTitle>
          <DialogDescription>
            {selectedCourt ? `${selectedCourt.name} on ${scheduleDate}` : 'Select a court and date first.'}
          </DialogDescription>
        </DialogHeader>
        <form className="grid gap-4" onSubmit={createOfflineBooking}>
          <div className="grid gap-2">
            <Label htmlFor="offline-customer">Customer name</Label>
            <Input
              id="offline-customer"
              value={booking.customerName}
              onChange={event => setBooking(current => ({ ...current, customerName: event.target.value }))}
              placeholder="Walk-in customer"
            />
          </div>
          <div className="grid gap-2">
            <Label htmlFor="offline-phone">
              Customer phone <span className="text-destructive">*</span>
            </Label>
            <Input
              id="offline-phone"
              value={booking.customerPhone}
              onChange={event => setBooking(current => ({ ...current, customerPhone: event.target.value }))}
              placeholder="+20 10 0000 0000"
              required
            />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <div className="grid gap-2">
              <Label>From</Label>
              <Select
                value={booking.fromHour}
                onValueChange={value => setBooking(current => ({ ...current, fromHour: value, toHour: Number(current.toHour) < Number(value) ? value : current.toHour }))}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {hours.map(hour => <SelectItem key={hour} value={String(hour)}>{formatHour(hour)}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
            <div className="grid gap-2">
              <Label>To</Label>
              <Select
                value={booking.toHour}
                onValueChange={value => setBooking(current => ({ ...current, toHour: value }))}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {hours.filter(hour => hour >= Number(booking.fromHour)).map(hour => <SelectItem key={hour} value={String(hour)}>{formatHour(hour)}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
          </div>
          <DialogFooter className="gap-2 sm:justify-end">
            <Button
              type="button"
              variant="outline"
              onClick={() => setOfflineOpen(false)}
              disabled={saving}
            >
              Cancel
            </Button>
            <Button
              type="submit"
              variant="default"
              disabled={saving || !scheduleCourtId}
            >
              {saving ? 'Saving…' : 'Confirm offline booking'}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

    <ReservationDetailsDialog
      reservation={selectedReservation}
      open={Boolean(selectedReservation)}
      onOpenChange={(open) => !open && setSelectedReservation(null)}
      onApprove={(res) => reviewPayment(res, true)}
      onReject={(res, reason) => reviewPayment(res, false, reason)}
    />
  </div></PageMotion></AppLayout>;
}
