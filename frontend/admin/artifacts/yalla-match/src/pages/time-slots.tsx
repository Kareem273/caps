import { useCallback, useEffect, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Badge } from '@/components/ui/badge';
import { Skeleton } from '@/components/ui/skeleton';
import { Lock, LockOpen, CalendarDays } from 'lucide-react';
import { apiAdmin, apiGet, getValidToken, ApiCourt } from '@/lib/yalla-api';
import { ScheduleRealtimeClient } from '@/lib/schedule-realtime';

type Slot = { hour: number; status: 'Available' | 'Blocked' | 'Held' | 'Booked'; reservationId?: string; blockId?: string; expired?: boolean };
const formatHour = (hour: number) => `${hour % 12 || 12}:00 ${hour >= 12 ? 'PM' : 'AM'}`;

export default function TimeSlots() {
  const [courts, setCourts] = useState<ApiCourt[]>([]), [courtId, setCourtId] = useState('');
  const [date, setDate] = useState(new Date().toISOString().slice(0, 10)), [slots, setSlots] = useState<Slot[]>([]);
  const [reason, setReason] = useState(''), [error, setError] = useState(''), [loading, setLoading] = useState(true);

  useEffect(() => {
    apiGet<ApiCourt[]>('/courts')
      .then(data => { setCourts(data); setCourtId(data[0]?.id || ''); })
      .catch(() => setError('Could not load courts.'))
      .finally(() => setLoading(false));
  }, []);

  const load = useCallback(() => {
    if (!courtId) return;
    setError('');
    apiGet<Slot[]>(`/courts/${courtId}/slots?date=${date}`)
      .then(setSlots)
      .catch(() => setError('Could not load slots.'));
  }, [courtId, date]);

  useEffect(() => { load(); }, [load]);

  useEffect(() => {
    const token = getValidToken();
    if (!token || !courtId) return;
    const client = new ScheduleRealtimeClient(
      () => getValidToken(),
      (event) => {
        if (event.courtId === courtId && (!event.date || event.date === date)) load();
      },
      load
    );
    client.subscribeCourt(courtId, date);
    return () => client.dispose();
  }, [courtId, date, load]);

  const toggle = async (slot: Slot) => {
    if (!courtId || slot.status === 'Booked' || slot.status === 'Held') return;
    try {
      if (slot.status === 'Blocked') await apiAdmin(`/admin/courts/${courtId}/slots/block?date=${date}&hour=${slot.hour}`, 'DELETE');
      else await apiAdmin(`/admin/courts/${courtId}/slots/block`, 'POST', { date, fromHour: slot.hour, toHour: slot.hour, reason });
      setReason('');
      load();
    } catch {
      setError('The slot could not be updated.');
    }
  };

  const selected = courts.find(c => c.id === courtId);
  return <AppLayout><div className="space-y-6"><div className="flex flex-col sm:flex-row justify-between gap-4"><div><h1 className="text-3xl font-bold">Time Slots</h1><p className="text-muted-foreground mt-1">Block or unblock court hours directly in the API.</p></div><Badge variant="destructive" className="h-fit self-start"><Lock className="w-3.5 h-3.5 mr-1"/>{slots.filter(s=>s.status==='Blocked').length} blocked</Badge></div><Card><CardContent className="p-4 grid sm:grid-cols-3 gap-4"><div><Label>Court</Label><Select value={courtId} onValueChange={setCourtId}><SelectTrigger className="mt-2"><SelectValue placeholder="Select court"/></SelectTrigger><SelectContent>{courts.map(c=><SelectItem key={c.id} value={c.id}>{c.name}</SelectItem>)}</SelectContent></Select></div><div><Label>Date</Label><Input className="mt-2" type="date" value={date} onChange={e=>setDate(e.target.value)}/></div><div><Label>Block reason (optional)</Label><Input className="mt-2" value={reason} onChange={e=>setReason(e.target.value)} placeholder="Maintenance"/></div></CardContent></Card>{error&&<p className="text-sm text-destructive">{error}</p>}<Card><CardHeader><CardTitle className="flex gap-2 items-center"><CalendarDays className="w-4 h-4 text-primary"/>{selected?.name || 'Court'} schedule</CardTitle></CardHeader><CardContent>{loading ? <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">{Array.from({ length: 12 }).map((_, idx) => <Skeleton key={idx} className="h-16 rounded-xl bg-muted/50" />)}</div> : <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">{slots.map(slot => { const locked = slot.status === 'Booked' || slot.status === 'Held'; return <button key={slot.hour} disabled={locked} onClick={()=>toggle(slot)} className={`rounded-xl border p-3 text-left transition-colors ${slot.status==='Available'?'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300 border-emerald-500/30 hover:bg-emerald-500/20 hover:border-emerald-500/50':slot.status==='Blocked'?'bg-rose-500/10 text-rose-700 dark:text-rose-300 border-rose-500/30 hover:bg-rose-500/20 hover:border-rose-500/50':slot.status==='Held'?'bg-amber-500/10 text-amber-700 dark:text-amber-300 border-amber-500/30 cursor-not-allowed':'bg-muted/40 text-muted-foreground border-border/40 opacity-60 cursor-not-allowed'}`}><b className="text-sm">{formatHour(slot.hour)}</b><span className="block text-xs mt-1">{slot.status==='Booked'?'Booked':slot.status==='Held'?'Held (10m)':slot.status==='Blocked'?<><LockOpen className="inline w-3 h-3 mr-1"/>Click to unblock</>:<><Lock className="inline w-3 h-3 mr-1"/>Click to block</>}</span></button>; })}</div>}</CardContent></Card></div></AppLayout>;
}
