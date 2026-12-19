import { type FormEvent, useEffect, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Clock, Download, MapPin, Pencil, Plus, RefreshCw, Trash2, Users } from 'lucide-react';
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

export default function Courts() {
  const [courts, setCourts] = useState<ApiCourt[]>([]);
  const [reservations, setReservations] = useState<ApiReservation[]>([]);
  const [openPlayByCourt, setOpenPlayByCourt] = useState<Record<string, boolean>>({});
  const [togglingCourtId, setTogglingCourtId] = useState<string | null>(null);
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
      apiGet<Array<{ courtId: string; isEnabled: boolean }>>('/open-matches/owner-templates').catch(() => []),
    ])
      .then(([courtData, reservationData, tplData]) => {
        setCourts(courtData);
        setReservations(reservationData);
        const map: Record<string, boolean> = {};
        for (const t of tplData || []) map[t.courtId] = !!t.isEnabled;
        setOpenPlayByCourt(map);
      })
      .catch(() => setError('Could not load courts from the API.'))
      .finally(() => setLoading(false));
  };

  useEffect(load, []);

  const updateForm = (field: keyof CourtForm, value: string) => setForm(current => ({ ...current, [field]: value }));
  const updateEditForm = (field: keyof CourtForm, value: string) => setEditForm(current => ({ ...current, [field]: value }));

  const toggleOpenPlay = async (court: ApiCourt) => {
    const next = !openPlayByCourt[court.id];
    setTogglingCourtId(court.id);
    setError('');
    try {
      await apiAdmin(`/open-matches/owner-templates/${court.id}/toggle`, 'PUT', { isEnabled: next });
      setOpenPlayByCourt(curr => ({ ...curr, [court.id]: next }));
    } catch {
      setError('Could not update Open Play approval for this court.');
    } finally {
      setTogglingCourtId(null);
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
            {normalizeSport(court.sportType) === 'Football' && (
              <div className="pt-2">
                <Button
                  type="button"
                  size="sm"
                  variant={openPlayByCourt[court.id] ? 'default' : 'outline'}
                  disabled={togglingCourtId === court.id}
                  onClick={() => void toggleOpenPlay(court)}
                  className="w-full h-8 text-xs font-semibold"
                >
                  {togglingCourtId === court.id
                    ? 'Saving...'
                    : openPlayByCourt[court.id]
                      ? 'Open Play Approved (Auto-Renew) ✓'
                      : 'Approve Open Play (Auto-Renew)'}
                </Button>
              </div>
            )}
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

  </div></PageMotion></AppLayout>;
}
