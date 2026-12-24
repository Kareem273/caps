import { type FormEvent, useEffect, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Clock, Download, MapPin, Pencil, Plus, RefreshCw, Settings2, Trash2, Users, Video } from 'lucide-react';
import { apiAdmin, apiAdminForm, apiGet, apiMediaUrl, type ApiCourt, type ApiReservation } from '@/lib/yalla-api';
import { downloadCourtsReport } from '@/lib/report-export';
import { PageMotion } from '@/components/page-motion';

type CourtForm = {
  name: string;
  place: string;
  price: string;
  locationUrl: string;
  paymentPhone: string;
  sportType: string;
};

const normalizeSport = (type?: string) => {
  const lower = (type || '').trim().toLowerCase();
  if (lower === 'handball' || lower === 'basketball') return 'Handball';
  if (lower === 'volleyball') return 'Volleyball';
  if (lower === 'multipurpose' || lower === 'multi' || lower === 'multi-purpose') return 'Multipurpose';
  if (lower === 'padel' || lower === 'tabletennis' || lower === 'table tennis') return 'Padel';
  return 'Football';
};

const sports = [
  { value: 'Football', label: 'كرة قدم (Football)' },
  { value: 'Handball', label: 'كرة يد (Handball)' },
  { value: 'Volleyball', label: 'كرة طائرة (Volleyball)' },
  { value: 'Padel', label: 'بادل (Padel)' },
  { value: 'Multipurpose', label: 'ملعب متعدد (Multipurpose)' },
];

const emptyForm: CourtForm = {
  name: '',
  place: 'مجمع مدرسة السويدي الرياضي',
  price: '',
  locationUrl: 'https://maps.google.com/?q=30.0587,31.3260',
  paymentPhone: '+20 100 000 0000',
  sportType: 'Football',
};

type OwnerOpenPlayConfig = {
  courtId: string;
  isEnabled: boolean;
  fromHour: number;
  toHour: number;
  isRecorded: boolean;
  daysOfWeekCsv: string;
};

const WEEK_DAYS = [
  { id: '0', label: 'Sun' },
  { id: '1', label: 'Mon' },
  { id: '2', label: 'Tue' },
  { id: '3', label: 'Wed' },
  { id: '4', label: 'Thu' },
  { id: '5', label: 'Fri' },
  { id: '6', label: 'Sat' },
];

export default function Courts() {
  const [courts, setCourts] = useState<ApiCourt[]>([]);
  const [reservations, setReservations] = useState<ApiReservation[]>([]);
  const [openPlayByCourt, setOpenPlayByCourt] = useState<Record<string, OwnerOpenPlayConfig>>({});
  const [togglingCourtId, setTogglingCourtId] = useState<string | null>(null);
  const [openPlayModalCourt, setOpenPlayModalCourt] = useState<ApiCourt | null>(null);
  const [opEnabled, setOpEnabled] = useState(true);
  const [opFromHour, setOpFromHour] = useState(20);
  const [opToHour, setOpToHour] = useState(21);
  const [opRecorded, setOpRecorded] = useState(false);
  const [opDays, setOpDays] = useState<string[]>(['0', '1', '2', '3', '4', '5', '6']);
  const [savingOpenPlay, setSavingOpenPlay] = useState(false);
  const [genCourtId, setGenCourtId] = useState('');
  const [genFromHour, setGenFromHour] = useState(20);
  const [genToHour, setGenToHour] = useState(21);
  const [genMaxPlayers, setGenMaxPlayers] = useState(10);
  const [genPrice, setGenPrice] = useState(65);
  const [genRecorded, setGenRecorded] = useState(false);
  const [genDays, setGenDays] = useState<string[]>(['0', '1', '2', '3', '4', '5', '6']);
  const [genSaving, setGenSaving] = useState(false);
  const [opNotice, setOpNotice] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [createOpen, setCreateOpen] = useState(false);
  const [editOpen, setEditOpen] = useState(false);
  const [editingCourt, setEditingCourt] = useState<ApiCourt | null>(null);
  const [saving, setSaving] = useState(false);
  const [form, setForm] = useState<CourtForm>(emptyForm);
  const [editForm, setEditForm] = useState<CourtForm>(emptyForm);
  const [image, setImage] = useState<File | null>(null);
  const [editImage, setEditImage] = useState<File | null>(null);

  const load = () => {
    setError('');
    setLoading(true);
    Promise.all([
      apiGet<ApiCourt[]>('/courts?mine=true'),
      apiGet<ApiReservation[]>('/reservations'),
      apiGet<Array<Partial<OwnerOpenPlayConfig> & { courtId: string }>>('/open-matches/owner-templates').catch(() => []),
    ])
      .then(([courtData, reservationData, tplData]) => {
        setCourts(courtData);
        const firstFootball = courtData.find(c => normalizeSport(c.sportType) === 'Football');
        if (firstFootball && !genCourtId) setGenCourtId(firstFootball.id);
        setReservations(reservationData);
        const map: Record<string, OwnerOpenPlayConfig> = {};
        for (const t of tplData || []) {
          map[t.courtId] = {
            courtId: t.courtId,
            isEnabled: !!t.isEnabled,
            fromHour: t.fromHour ?? 20,
            toHour: t.toHour ?? 21,
            isRecorded: !!t.isRecorded,
            daysOfWeekCsv: t.daysOfWeekCsv || '0,1,2,3,4,5,6',
          };
        }
        setOpenPlayByCourt(map);
      })
      .catch(() => setError('Could not load courts from the API.'))
      .finally(() => setLoading(false));
  };

  useEffect(load, []);

  const updateForm = (field: keyof CourtForm, value: string) => setForm(current => ({ ...current, [field]: value }));
  const updateEditForm = (field: keyof CourtForm, value: string) => setEditForm(current => ({ ...current, [field]: value }));

  const toggleOpenPlay = async (court: ApiCourt) => {
    const currCfg = openPlayByCourt[court.id];
    const next = !(currCfg?.isEnabled ?? false);
    setTogglingCourtId(court.id);
    setError('');
    try {
      const res = await apiAdmin<Partial<OwnerOpenPlayConfig>>(`/open-matches/owner-templates/${court.id}/toggle`, 'PUT', { isEnabled: next });
      setOpenPlayByCourt(curr => ({
        ...curr,
        [court.id]: {
          courtId: court.id,
          isEnabled: next,
          fromHour: res?.fromHour ?? curr[court.id]?.fromHour ?? 20,
          toHour: res?.toHour ?? curr[court.id]?.toHour ?? 21,
          isRecorded: res?.isRecorded ?? curr[court.id]?.isRecorded ?? false,
          daysOfWeekCsv: res?.daysOfWeekCsv || curr[court.id]?.daysOfWeekCsv || '0,1,2,3,4,5,6',
        },
      }));
    } catch {
      setError('Could not update Open Play approval for this court.');
    } finally {
      setTogglingCourtId(null);
    }
  };

  const openOpenPlayDialog = (court: ApiCourt) => {
    const cfg = openPlayByCourt[court.id];
    setOpenPlayModalCourt(court);
    setOpEnabled(cfg?.isEnabled ?? true);
    setOpFromHour(cfg?.fromHour ?? 20);
    setOpToHour(cfg?.toHour ?? 21);
    setOpRecorded(cfg?.isRecorded ?? false);
    const parsedDays = (cfg?.daysOfWeekCsv || '0,1,2,3,4,5,6')
      .split(',')
      .map(d => d.trim())
      .filter(Boolean);
    setOpDays(parsedDays.length > 0 ? parsedDays : ['0', '1', '2', '3', '4', '5', '6']);
    setError('');
  };

  const saveOpenPlaySettings = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!openPlayModalCourt) return;
    const fromHour = Math.max(0, Math.min(22, Number(opFromHour)));
    const toHour = Math.max(fromHour, Math.min(23, Number(opToHour)));
    const daysOfWeekCsv = opDays.length > 0 ? opDays.join(',') : '0,1,2,3,4,5,6';

    setSavingOpenPlay(true);
    setError('');
    try {
      await apiAdmin(`/open-matches/owner-templates/${openPlayModalCourt.id}/toggle`, 'PUT', {
        isEnabled: opEnabled,
        fromHour,
        toHour,
        daysOfWeekCsv,
        isRecorded: opRecorded,
      });
      setOpenPlayByCourt(curr => ({
        ...curr,
        [openPlayModalCourt.id]: {
          courtId: openPlayModalCourt.id,
          isEnabled: opEnabled,
          fromHour,
          toHour,
          isRecorded: opRecorded,
          daysOfWeekCsv,
        },
      }));
      setOpenPlayModalCourt(null);
    } catch {
      setError('Could not save Open Play schedule and recording settings.');
    } finally {
      setSavingOpenPlay(false);
    }
  };

  const openEditDialog = (court: ApiCourt) => {
    setEditingCourt(court);
    setEditForm({
      name: court.name,
      place: court.place,
      price: String(court.price),
      locationUrl: court.locationUrl || '',
      paymentPhone: court.paymentPhone || '',
      sportType: normalizeSport(court.sportType),
    });
    setEditImage(null);
    setError('');
    setEditOpen(true);
  };

  const createCourt = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const price = Number(form.price);
    if (!form.name.trim() || !form.place.trim() || !form.paymentPhone.trim() || !form.locationUrl.trim() || !image || !Number.isFinite(price) || price <= 0) {
      setError('Enter all court details and select a court image.');
      return;
    }

    setSaving(true);
    setError('');
    try {
      const payload = new FormData();
      payload.append('name', form.name.trim());
      payload.append('place', form.place.trim());
      payload.append('price', price.toString());
      payload.append('locationUrl', form.locationUrl.trim());
      payload.append('paymentPhone', form.paymentPhone.trim());
      payload.append('sportType', form.sportType);
      payload.append('image', image);
      await apiAdminForm<ApiCourt>('/courts/image', payload);
      setCreateOpen(false);
      setForm(emptyForm);
      setImage(null);
      load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not add the court.');
    } finally {
      setSaving(false);
    }
  };

  const saveEditedCourt = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!editingCourt) return;
    const price = Number(editForm.price);
    if (!editForm.name.trim() || !editForm.place.trim() || !editForm.paymentPhone.trim() || !editForm.locationUrl.trim() || !Number.isFinite(price) || price <= 0) {
      setError('Enter all court details correctly.');
      return;
    }

    setSaving(true);
    setError('');
    try {
      const payload = new FormData();
      payload.append('name', editForm.name.trim());
      payload.append('place', editForm.place.trim());
      payload.append('price', price.toString());
      payload.append('locationUrl', editForm.locationUrl.trim());
      payload.append('paymentPhone', editForm.paymentPhone.trim());
      payload.append('sportType', editForm.sportType);
      if (editImage) {
        payload.append('image', editImage);
      }
      await apiAdminForm<ApiCourt>(`/courts/${editingCourt.id}`, payload, 'PUT');
      setEditOpen(false);
      setEditingCourt(null);
      setEditImage(null);
      load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not update court.');
    } finally {
      setSaving(false);
    }
  };

  const deleteCourt = async (court: ApiCourt) => {
    if (!window.confirm(`Are you sure you want to deactivate or delete "${court.name}"?`)) return;
    try {
      await apiAdmin(`/courts/${court.id}`, 'DELETE');
      load();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Could not delete court.');
    }
  };

  return <AppLayout><PageMotion loading={loading}><div className="flex flex-col gap-5">
    <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
      <div><h1 className="text-2xl sm:text-3xl font-bold tracking-tight text-foreground">Courts</h1></div>
      <div className="flex items-center gap-2">
        <Button variant="outline" size="sm" onClick={load}><RefreshCw className="mr-1.5 w-3.5 h-3.5" />Refresh</Button>
        <Button variant="outline" size="sm" onClick={() => downloadCourtsReport(courts, reservations)} disabled={courts.length === 0}><Download className="mr-1.5 w-3.5 h-3.5" />Excel</Button>
        <Button variant="default" size="sm" onClick={() => setCreateOpen(true)}><Plus className="mr-1.5 w-3.5 h-3.5" />Add Court</Button>
      </div>
    </div>
    {error && <p className="text-sm text-rose-500">{error}</p>}
    {opNotice && <p className="text-sm text-emerald-600 dark:text-emerald-400 font-medium">{opNotice}</p>}
    {(() => {
      const footballCourts = courts.filter(c => normalizeSport(c.sportType) === 'Football');
      if (footballCourts.length === 0) return null;
      const targetCourtId = genCourtId || footballCourts[0].id;
      return (
        <Card className="p-5">
          <form
            className="space-y-4"
            onSubmit={async (e) => {
              e.preventDefault();
              if (!targetCourtId) return;
              const fromH = Math.max(0, Math.min(22, Number(genFromHour)));
              const toH = Math.max(fromH, Math.min(23, Number(genToHour)));
              const daysCsv = genDays.length > 0 ? genDays.join(',') : '0,1,2,3,4,5,6';
              setGenSaving(true);
              setError('');
              setOpNotice('');
              try {
                const res = await apiAdmin<{ autoCreatedMatches?: number }>(
                  `/open-matches/owner-templates/${targetCourtId}/toggle`,
                  'PUT',
                  {
                    isEnabled: true,
                    fromHour: fromH,
                    toHour: toH,
                    maxPlayers: Number(genMaxPlayers) || 10,
                    perPlayerPrice: Number(genPrice) || 65,
                    isRecorded: genRecorded,
                    daysOfWeekCsv: daysCsv,
                  },
                );
                setOpenPlayByCourt(curr => ({
                  ...curr,
                  [targetCourtId]: {
                    courtId: targetCourtId,
                    isEnabled: true,
                    fromHour: fromH,
                    toHour: toH,
                    isRecorded: genRecorded,
                    daysOfWeekCsv: daysCsv,
                  },
                }));
                setOpNotice(
                  `Open Play schedule saved (${fromH}:00–${toH + 1}:00, ${genDays.length === 7 ? 'All Days' : `${genDays.length} day(s)`}, ${genRecorded ? 'Recording Allowed' : 'Not Recorded'}) — created ${res?.autoCreatedMatches ?? 0} match(es).`,
                );
              } catch {
                setError('Could not save Open Play schedule.');
              } finally {
                setGenSaving(false);
              }
            }}
          >
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div>
                <h2 className="text-base font-semibold">Open Play Schedule &amp; Generator</h2>
                <p className="text-xs text-muted-foreground">حدد الملعب والمواعيد والأيام المسموحة والسماح بالتصوير</p>
              </div>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-5 gap-3">
              <select
                className="rounded-xl border border-border bg-background/70 px-3 py-2 text-sm"
                value={targetCourtId}
                onChange={(e) => setGenCourtId(e.target.value)}
              >
                {footballCourts.map((c) => (
                  <option key={c.id} value={c.id}>{c.name}</option>
                ))}
              </select>
              <Input
                type="number"
                min={0}
                max={22}
                value={genFromHour}
                onChange={(e) => {
                  const val = Number(e.target.value);
                  setGenFromHour(val);
                  if (genToHour < val) setGenToHour(val);
                }}
                placeholder="From Hour"
              />
              <Input
                type="number"
                min={genFromHour}
                max={23}
                value={genToHour}
                onChange={(e) => setGenToHour(Number(e.target.value))}
                placeholder="Last Slot Hour"
              />
              <Input
                type="number"
                min={4}
                max={22}
                value={genMaxPlayers}
                onChange={(e) => setGenMaxPlayers(Number(e.target.value))}
                placeholder="Max Players"
              />
              <Input
                type="number"
                min={10}
                value={genPrice}
                onChange={(e) => setGenPrice(Number(e.target.value))}
                placeholder="Price / Player (EGP)"
              />
            </div>
            <div className="flex flex-wrap items-center gap-1.5 text-xs">
              {Array.from(
                { length: Math.max(1, Math.min(23, genToHour) - Math.max(0, genFromHour) + 1) },
                (_, idx) => {
                  const h = Math.max(0, genFromHour) + idx;
                  if (h > 23) return null;
                  const rec = genRecorded && idx % 2 === 1;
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
                },
              )}
            </div>
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex flex-wrap items-center gap-1.5">
                {WEEK_DAYS.map((d) => {
                  const active = genDays.includes(d.id);
                  return (
                    <button
                      key={d.id}
                      type="button"
                      onClick={() =>
                        setGenDays((prev) =>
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
                  onClick={() => setGenRecorded((v) => !v)}
                  className={`rounded-full px-3.5 py-2 text-xs font-semibold border transition-colors cursor-pointer ${
                    genRecorded
                      ? 'border-emerald-500/50 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400'
                      : 'border-border/70 bg-background/60 text-muted-foreground hover:text-foreground'
                  }`}
                >
                  {genRecorded ? 'Recording Allowed ✓' : 'No Recording'}
                </button>
                <Button type="submit" disabled={genSaving} className="rounded-full gap-1.5">
                  <Plus className="w-4 h-4" />
                  {genSaving ? 'Saving...' : 'Save & Generate Open Play'}
                </Button>
              </div>
            </div>
          </form>
        </Card>
      );
    })()}
    <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-5">{courts.map(court => {
      const count = reservations.filter(reservation => reservation.courtId === court.id).length;
      return <Card key={court.id} className="overflow-hidden flex flex-col card-hover-glow transition-all">
        <div className="relative h-28 w-full yalla-court-banner overflow-hidden">
          <svg
            viewBox="0 0 280 112"
            className="pointer-events-none absolute inset-0 z-0 h-full w-full"
            fill="none"
            aria-hidden="true"
          >
            <rect x="14" y="10" width="252" height="92" rx="3" stroke="rgba(255,255,255,0.62)" strokeWidth="1.4" />
            <line x1="140" y1="10" x2="140" y2="102" stroke="rgba(255,255,255,0.55)" strokeWidth="1.3" />
            <circle cx="140" cy="56" r="18" stroke="rgba(255,255,255,0.55)" strokeWidth="1.3" />
            <circle cx="140" cy="56" r="2.5" fill="rgba(255,255,255,0.75)" />
            <rect x="14" y="32" width="32" height="48" stroke="rgba(255,255,255,0.55)" strokeWidth="1.3" />
            <rect x="234" y="32" width="32" height="48" stroke="rgba(255,255,255,0.55)" strokeWidth="1.3" />
          </svg>
          <img
            className="relative z-10 h-full w-full object-cover opacity-90"
            src={apiMediaUrl(`/api/courts/${court.id}/image`)}
            alt={court.name}
            onError={(e) => { e.currentTarget.style.display = 'none'; }}
          />
          <div className="absolute top-2.5 right-2.5 z-20 flex gap-1.5">
            <button
              type="button"
              onClick={() => openEditDialog(court)}
              className="h-7 w-7 rounded-full bg-black/45 hover:bg-black/65 text-white backdrop-blur-md flex items-center justify-center transition-colors cursor-pointer"
              title="Edit court"
            >
              <Pencil className="w-3.5 h-3.5" />
            </button>
            <button
              type="button"
              onClick={() => void deleteCourt(court)}
              className="h-7 w-7 rounded-full bg-black/45 hover:bg-rose-600/80 text-white backdrop-blur-md flex items-center justify-center transition-colors cursor-pointer"
              title="Delete court"
            >
              <Trash2 className="w-3.5 h-3.5" />
            </button>
          </div>
        </div>
        <CardContent className="p-4 flex-1 flex flex-col justify-between gap-3">
          <div className="space-y-2">
            <h3 className="text-base font-bold text-foreground leading-snug">{court.name}</h3>
            <Badge variant="success" className="text-[11px]">
              {normalizeSport(court.sportType)}
            </Badge>
            <div className="space-y-1 text-xs text-muted-foreground pt-1">
              <p>EGP {court.price} / hour · {count} bookings</p>
              <p>Payment {court.paymentPhone || '—'}</p>
              <p className="flex items-center gap-1 truncate"><MapPin className="w-3 h-3 shrink-0" />{court.place}</p>
            </div>
            {normalizeSport(court.sportType) === 'Football' && (() => {
              const cfg = openPlayByCourt[court.id];
              const isEnabled = !!cfg?.isEnabled;
              return (
                <div className="pt-2 space-y-1.5">
                  <div className="flex items-center gap-1.5">
                    <Button
                      type="button"
                      size="sm"
                      variant={isEnabled ? 'default' : 'outline'}
                      disabled={togglingCourtId === court.id}
                      onClick={() => void toggleOpenPlay(court)}
                      className="flex-1 h-8 text-xs font-semibold"
                    >
                      {togglingCourtId === court.id
                        ? 'Saving...'
                        : isEnabled
                          ? 'Open Play Approved ✓'
                          : 'Approve Open Play'}
                    </Button>
                    <Button
                      type="button"
                      size="sm"
                      variant="outline"
                      onClick={() => openOpenPlayDialog(court)}
                      className="h-8 px-2.5 text-xs font-semibold gap-1"
                      title="Configure Open Play hours, days, and recording"
                    >
                      <Settings2 className="w-3.5 h-3.5" />
                      Schedule
                    </Button>
                  </div>
                  {isEnabled && cfg && (
                    <p className="text-[11px] text-muted-foreground flex items-center justify-between px-0.5">
                      <span>{cfg.fromHour}:00–{cfg.toHour + 1}:00 • {cfg.daysOfWeekCsv.split(',').length === 7 ? 'All Days' : `${cfg.daysOfWeekCsv.split(',').length} Days`}</span>
                      <span className={cfg.isRecorded ? 'text-emerald-600 dark:text-emerald-400 font-medium' : ''}>
                        {cfg.isRecorded ? 'Recording Allowed' : 'No Recording'}
                      </span>
                    </p>
                  )}
                </div>
              );
            })()}
          </div>
          <div className="flex items-center justify-between pt-2 border-t border-border/40 dark:border-white/[0.06] text-xs">
            {court.locationUrl ? (
              <a
                href={court.locationUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="text-emerald-600 dark:text-emerald-400 hover:underline font-medium"
              >
                Open in Google Maps
              </a>
            ) : <span />}
            <a
              href={`/reservations?court=${court.id}`}
              className="inline-flex items-center gap-1 text-muted-foreground hover:text-foreground font-medium"
            >
              <Clock className="w-3 h-3" />Schedule
            </a>
          </div>
        </CardContent>
      </Card>;
    })}
      {/* Create Court Dropzone Tile */}
      <button
        type="button"
        onClick={() => setCreateOpen(true)}
        onDragOver={(e) => e.preventDefault()}
        onDrop={(e) => {
          e.preventDefault();
          const file = e.dataTransfer.files?.[0];
          if (file && file.type.startsWith('image/')) {
            setImage(file);
            setCreateOpen(true);
          }
        }}
        className="min-h-[260px] rounded-[20px] border border-dashed border-border/70 dark:border-white/15 bg-card/40 dark:bg-white/[0.03] hover:bg-card/70 dark:hover:bg-white/[0.06] hover:border-emerald-500/40 backdrop-blur-xl flex flex-col items-center justify-center gap-2 p-6 text-center transition-all cursor-pointer"
      >
        <Plus className="w-6 h-6 text-muted-foreground" />
        <span className="text-sm text-muted-foreground max-w-[180px]">
          Drop an image or create a new court
        </span>
      </button>
    </div>

    {/* Add Court Dialog */}
    <Dialog open={createOpen} onOpenChange={setCreateOpen}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader><DialogTitle>Add a court</DialogTitle><DialogDescription>The new court will be saved directly in the database.</DialogDescription></DialogHeader>
        <form className="grid gap-4" onSubmit={createCourt}>
          <div className="grid gap-2"><Label htmlFor="court-name">Court name</Label><Input id="court-name" value={form.name} onChange={event => updateForm('name', event.target.value)} placeholder="مثال: ملعب مدرسة السويدي لكرة القدم" /></div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4"><div className="grid gap-2"><Label htmlFor="court-sport">Sport type</Label><Select value={normalizeSport(form.sportType)} onValueChange={value => updateForm('sportType', value)}>
                <SelectTrigger id="court-sport">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {sports.map(s => <SelectItem key={s.value} value={s.value}>{s.label}</SelectItem>)}
                </SelectContent>
              </Select></div><div className="grid gap-2"><Label htmlFor="court-price">Hourly price (EGP)</Label><Input id="court-price" type="number" min="1" step="0.01" value={form.price} onChange={event => updateForm('price', event.target.value)} placeholder="250" /></div></div>
          <div className="grid gap-2"><Label htmlFor="court-place">Place / area</Label><Input id="court-place" value={form.place} onChange={event => updateForm('place', event.target.value)} placeholder="مجمع مدرسة السويدي الرياضي" /></div>
          <div className="grid gap-2"><Label htmlFor="court-location">Google Maps location link</Label><Input id="court-location" type="url" value={form.locationUrl} onChange={event => updateForm('locationUrl', event.target.value)} placeholder="https://maps.google.com/..." /></div>
          <div className="grid gap-2"><Label htmlFor="court-phone">Payment phone</Label><Input id="court-phone" value={form.paymentPhone} onChange={event => updateForm('paymentPhone', event.target.value)} placeholder="+20 10 0000 0000" /></div>
          <div className="grid gap-2"><Label htmlFor="court-image">Court image</Label><Input id="court-image" type="file" accept="image/*" required={!image} onChange={event => setImage(event.target.files?.[0] || null)} /><p className="text-xs text-muted-foreground">{image ? `Selected: ${image.name}` : 'An image is required for every new court.'}</p></div>
          <DialogFooter className="gap-2 sm:justify-end"><Button type="button" variant="outline" onClick={() => setCreateOpen(false)} disabled={saving}>Cancel</Button><Button type="submit" variant="default" disabled={saving}>{saving ? 'Saving…' : 'Add court'}</Button></DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

    {/* Edit Court Dialog */}
    <Dialog open={editOpen} onOpenChange={setEditOpen}>
      <DialogContent className="sm:max-w-lg">
        <DialogHeader><DialogTitle>Edit court details (تعديل بيانات الملعب)</DialogTitle><DialogDescription>Update court information and image in the database.</DialogDescription></DialogHeader>
        <form className="grid gap-4" onSubmit={saveEditedCourt}>
          <div className="grid gap-2"><Label htmlFor="edit-court-name">Court name</Label><Input id="edit-court-name" value={editForm.name} onChange={event => updateEditForm('name', event.target.value)} placeholder="مثال: ملعب مدرسة السويدي لكرة القدم" /></div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4"><div className="grid gap-2"><Label htmlFor="edit-court-sport">Sport type</Label><Select value={normalizeSport(editForm.sportType)} onValueChange={value => updateEditForm('sportType', value)}>
                <SelectTrigger id="edit-court-sport">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {sports.map(s => <SelectItem key={s.value} value={s.value}>{s.label}</SelectItem>)}
                </SelectContent>
              </Select></div><div className="grid gap-2"><Label htmlFor="edit-court-price">Hourly price (EGP)</Label><Input id="edit-court-price" type="number" min="1" step="0.01" value={editForm.price} onChange={event => updateEditForm('price', event.target.value)} placeholder="250" /></div></div>
          <div className="grid gap-2"><Label htmlFor="edit-court-place">Place / area</Label><Input id="edit-court-place" value={editForm.place} onChange={event => updateEditForm('place', event.target.value)} placeholder="مجمع مدرسة السويدي الرياضي" /></div>
          <div className="grid gap-2"><Label htmlFor="edit-court-location">Google Maps location link</Label><Input id="edit-court-location" type="url" value={editForm.locationUrl} onChange={event => updateEditForm('locationUrl', event.target.value)} placeholder="https://maps.google.com/..." /></div>
          <div className="grid gap-2"><Label htmlFor="edit-court-phone">Payment phone</Label><Input id="edit-court-phone" value={editForm.paymentPhone} onChange={event => updateEditForm('paymentPhone', event.target.value)} placeholder="+20 10 0000 0000" /></div>
          <div className="grid gap-2"><Label htmlFor="edit-court-image">New court image (optional)</Label><Input id="edit-court-image" type="file" accept="image/*" onChange={event => setEditImage(event.target.files?.[0] || null)} /><p className="text-xs text-muted-foreground">Leave empty to keep current court image.</p></div>
          <DialogFooter className="gap-2 sm:justify-end"><Button type="button" variant="outline" onClick={() => setEditOpen(false)} disabled={saving}>Cancel</Button><Button type="submit" variant="default" disabled={saving}>{saving ? 'Saving…' : 'Save changes'}</Button></DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

    {/* Open Play Schedule & Recording Dialog */}
    <Dialog open={!!openPlayModalCourt} onOpenChange={(open) => { if (!open) setOpenPlayModalCourt(null); }}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle>Open Play Schedule &amp; Recording</DialogTitle>
          <DialogDescription>
            {openPlayModalCourt ? `${openPlayModalCourt.name} — حدد المواعيد والأيام والسماح بالتصوير` : ''}
          </DialogDescription>
        </DialogHeader>
        <form className="grid gap-4" onSubmit={saveOpenPlaySettings}>
          <div className="flex items-center justify-between rounded-xl border border-border/60 px-3.5 py-2.5">
            <div>
              <p className="text-sm font-medium">Enable Open Play</p>
              <p className="text-xs text-muted-foreground">Auto-create daily 1-hour slots</p>
            </div>
            <Button
              type="button"
              size="sm"
              variant={opEnabled ? 'default' : 'outline'}
              onClick={() => setOpEnabled(v => !v)}
            >
              {opEnabled ? 'Enabled ✓' : 'Disabled'}
            </Button>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div className="grid gap-1.5">
              <Label htmlFor="op-from-hour">From Hour (Start)</Label>
              <Input
                id="op-from-hour"
                type="number"
                min="0"
                max="22"
                value={opFromHour}
                onChange={(e) => {
                  const nextFrom = Number(e.target.value);
                  setOpFromHour(nextFrom);
                  if (opToHour < nextFrom) setOpToHour(nextFrom);
                }}
              />
            </div>
            <div className="grid gap-1.5">
              <Label htmlFor="op-to-hour">Last Slot Hour</Label>
              <Input
                id="op-to-hour"
                type="number"
                min={opFromHour}
                max="23"
                value={opToHour}
                onChange={(e) => setOpToHour(Number(e.target.value))}
              />
            </div>
          </div>
          <p className="text-xs text-muted-foreground -mt-2">
            Generates hourly slots from {opFromHour}:00 to {Math.max(opFromHour, opToHour) + 1}:00.
          </p>

          <div className="grid gap-2">
            <Label>Allowed Days</Label>
            <div className="flex flex-wrap gap-1.5">
              {WEEK_DAYS.map((d) => {
                const active = opDays.includes(d.id);
                return (
                  <button
                    key={d.id}
                    type="button"
                    onClick={() =>
                      setOpDays((prev) =>
                        prev.includes(d.id)
                          ? prev.length > 1 ? prev.filter((x) => x !== d.id) : prev
                          : [...prev, d.id].sort((a, b) => Number(a) - Number(b)),
                      )
                    }
                    className={`rounded-full px-3 py-1 text-xs font-semibold border transition-colors cursor-pointer ${
                      active
                        ? 'border-emerald-500/50 bg-emerald-500/15 text-emerald-700 dark:text-emerald-400'
                        : 'border-border/60 bg-background/60 text-muted-foreground hover:text-foreground'
                    }`}
                  >
                    {d.label}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="flex items-center justify-between rounded-xl border border-border/60 px-3.5 py-2.5">
            <div className="flex items-center gap-2">
              <Video className="w-4 h-4 text-emerald-500" />
              <div>
                <p className="text-sm font-medium">Allow Recording (السماح بالتصوير)</p>
                <p className="text-xs text-muted-foreground">
                  {opRecorded ? 'Alternates Not Recorded & Recorded slots' : 'All Open Play slots will be Not Recorded'}
                </p>
              </div>
            </div>
            <Button
              type="button"
              size="sm"
              variant={opRecorded ? 'default' : 'outline'}
              onClick={() => setOpRecorded(v => !v)}
            >
              {opRecorded ? 'Allowed ✓' : 'Not Allowed'}
            </Button>
          </div>

          <DialogFooter className="gap-2 sm:justify-end">
            <Button type="button" variant="outline" onClick={() => setOpenPlayModalCourt(null)} disabled={savingOpenPlay}>
              Cancel
            </Button>
            <Button type="submit" disabled={savingOpenPlay}>
              {savingOpenPlay ? 'Saving…' : 'Save Schedule'}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>

  </div></PageMotion></AppLayout>;
}
