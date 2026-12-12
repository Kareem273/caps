import { useEffect, useRef, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Badge } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { QrCode, ScanLine, CheckCircle2, AlertCircle, Keyboard, Camera, X } from 'lucide-react';
import { PageMotion } from '@/components/page-motion';

const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:5000/api';

type Reservation = {
  id: string;
  courtName?: string;
  customerName?: string;
  customerPhone?: string;
  date?: string;
  fromHour?: number;
  toHour?: number;
  status?: string;
  paymentStatus?: string;
  qrToken?: string;
};

async function api(path: string, token: string, body: unknown) {
  const response = await fetch(`${API_URL}${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error((await response.text()) || 'Request failed');
  return response.json() as Promise<Reservation>;
}

function loadHtml5QrcodeClass(): Promise<any> {
  return new Promise((resolve, reject) => {
    if ((window as any).Html5Qrcode) {
      resolve((window as any).Html5Qrcode);
      return;
    }
    const script = document.createElement('script');
    script.src = 'https://unpkg.com/html5-qrcode@2.3.8/html5-qrcode.min.js';
    script.onload = () => resolve((window as any).Html5Qrcode);
    script.onerror = () => reject(new Error('Failed to load QR scanner library'));
    document.body.appendChild(script);
  });
}

export default function CheckIn() {
  const [code, setCode] = useState('');
  const [reservation, setReservation] = useState<Reservation | null>(null);
  const [message, setMessage] = useState('');
  const [loading, setLoading] = useState(false);
  const [scannerOpen, setScannerOpen] = useState(false);
  const [cameraError, setCameraError] = useState('');
  const qrScannerRef = useRef<any>(null);
  const token = localStorage.getItem('yalla-admin-token') || '';

  const validateCode = async (targetCode: string) => {
    const trimmed = targetCode.trim();
    if (!trimmed) return;
    if (!token) { setMessage('Please sign in to the dashboard first.'); return; }
    setLoading(true); setMessage(''); setReservation(null);
    try {
      let result: Reservation;
      try {
        result = await api('/admin/qr/validate', token, { qrToken: trimmed });
      } catch {
        const tracking = await fetch(`${API_URL}/tracking/${encodeURIComponent(trimmed)}`);
        if (!tracking.ok) throw new Error('Reservation not found');
        const tracked = await tracking.json() as Reservation;
        if (!tracked.qrToken) throw new Error('Reservation does not have a QR token');
        result = await api('/admin/qr/validate', token, { qrToken: tracked.qrToken });
      }
      setReservation(result);
      setMessage('Booking QR validated successfully.');
    } catch {
      setMessage('Reservation was not found. Scan the QR code again or enter the booking tracking code exactly.');
    } finally { setLoading(false); }
  };

  const validate = () => validateCode(code);

  const checkIn = async () => {
    if (!reservation?.qrToken || !token) return;
    setLoading(true); setMessage('');
    try {
      const result = await api('/admin/qr/check-in', token, { qrToken: reservation.qrToken });
      setReservation(result); setMessage('Customer checked in successfully.');
    } catch {
      setMessage('Check-in could not be completed. The reservation must be confirmed and not already checked in.');
    } finally { setLoading(false); }
  };

  const stopCameraScanner = async () => {
    if (qrScannerRef.current) {
      try {
        if (qrScannerRef.current.isScanning) {
          await qrScannerRef.current.stop();
        }
        qrScannerRef.current.clear();
      } catch {
        // ignore
      }
      qrScannerRef.current = null;
    }
  };

  const closeScannerModal = async () => {
    await stopCameraScanner();
    setScannerOpen(false);
  };

  const startCameraScanner = async () => {
    setCameraError('');
    setScannerOpen(true);
  };

  useEffect(() => {
    if (!scannerOpen) return;

    let isMounted = true;
    const initScanner = async () => {
      try {
        const Html5QrcodeClass = await loadHtml5QrcodeClass();
        if (!isMounted) return;

        await new Promise(r => setTimeout(r, 200));
        if (!isMounted) return;

        const html5QrCode = new Html5QrcodeClass('qr-reader-canvas');
        qrScannerRef.current = html5QrCode;

        await html5QrCode.start(
          { facingMode: 'environment' },
          { fps: 10, qrbox: { width: 250, height: 250 } },
          (decodedText: string) => {
            setCode(decodedText);
            void closeScannerModal();
            void validateCode(decodedText);
          },
          () => {
            // frame error - harmless
          }
        );
      } catch (err) {
        if (isMounted) {
          setCameraError('Unable to access camera. Please check camera permissions or type the QR code manually.');
        }
      }
    };

    void initScanner();

    return () => {
      isMounted = false;
      void stopCameraScanner();
    };
  }, [scannerOpen]);

  return <AppLayout>
    <PageMotion>
      <div className="space-y-5">
      <div>
        <h1 className="text-2xl sm:text-3xl font-bold tracking-tight text-foreground">QR Check-in</h1>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-5 items-stretch">
        <Card className="flex flex-col justify-between">
          <CardHeader className="pb-3">
            <CardTitle className="text-base font-semibold">Scan or enter booking code</CardTitle>
          </CardHeader>
          <CardContent className="space-y-4 flex-1 flex flex-col justify-between">
            <div className="space-y-3">
              <div className="relative">
                <Keyboard className="absolute left-3.5 top-3.5 w-4 h-4 text-muted-foreground"/>
                <Input
                  className="pl-10 h-11 rounded-xl"
                  value={code}
                  onChange={e=>setCode(e.target.value)}
                  onKeyDown={e=>e.key==='Enter'&&validate()}
                  placeholder="Paste QR token or YM tracking code"
                />
              </div>
              <div className="flex flex-wrap items-center gap-2.5">
                <Button variant="default" className="h-10 px-5" onClick={validate} disabled={loading}>
                  <ScanLine className="mr-2 w-4 h-4" />{loading ? 'Checking…' : 'Validate'}
                </Button>
                <Button variant="outline" className="h-10 px-4" onClick={() => void startCameraScanner()}>
                  <Camera className="mr-2 w-4 h-4" />Scan Camera
                </Button>
              </div>
              <div className="pt-3 pb-1 flex justify-center">
                <div className="rounded-2xl bg-white p-3.5 border border-emerald-500/30 shadow-[0_0_24px_rgba(34,197,94,0.22)]">
                  <svg width="104" height="104" viewBox="0 0 29 29" fill="none" aria-hidden="true">
                    <rect x="1" y="1" width="7" height="7" rx="1.2" stroke="#0b1f14" strokeWidth="1.6" />
                    <rect x="3.2" y="3.2" width="2.6" height="2.6" rx="0.5" fill="#0b1f14" />
                    <rect x="21" y="1" width="7" height="7" rx="1.2" stroke="#0b1f14" strokeWidth="1.6" />
                    <rect x="23.2" y="3.2" width="2.6" height="2.6" rx="0.5" fill="#0b1f14" />
                    <rect x="1" y="21" width="7" height="7" rx="1.2" stroke="#0b1f14" strokeWidth="1.6" />
                    <rect x="3.2" y="23.2" width="2.6" height="2.6" rx="0.5" fill="#0b1f14" />
                    <path
                      d="M11 2h2v2h-2zM15 2h2v4h-2zM11 6h3v2h-3zM2 11h4v2H2zM8 11h3v2H8zM13 10h3v3h-3zM18 11h2v3h-2zM23 11h4v2h-4zM3 15h3v3H3zM9 15h3v2H9zM14 15h4v4h-4zM20 16h3v2h-3zM25 15h2v4h-2zM11 21h2v3h-2zM15 21h3v2h-3zM20 20h4v3h-4zM26 21h2v2h-2zM11 25h4v2h-4zM17 24h2v3h-2zM21 25h3v2h-3zM25 25h3v3h-3z"
                      fill="#0b1f14"
                    />
                  </svg>
                </div>
              </div>
            </div>
            <div className="space-y-2 pt-2">
              <p className="text-xs text-muted-foreground">Booking verified instantly against the live schedule.</p>
              {message && (
                <div className={message.includes('successfully') ? 'flex items-center gap-2 text-emerald-500 text-xs font-medium' : 'flex items-center gap-2 text-rose-400 text-xs font-medium'}>
                  {message.includes('successfully') ? <CheckCircle2 className="w-4 h-4 shrink-0"/> : <AlertCircle className="w-4 h-4 shrink-0"/>}
                  <span>{message}</span>
                </div>
              )}
            </div>
          </CardContent>
        </Card>

        {reservation ? (
          <Card className="flex flex-col justify-between">
            <CardHeader className="pb-3">
              <div className="flex items-center justify-between gap-2">
                <Badge variant={reservation.status === 'CheckedIn' ? 'secondary' : reservation.status === 'Confirmed' ? 'success' : 'warning'}>
                  {reservation.status === 'CheckedIn' ? 'Already Checked In' : 'Booking matched'}
                </Badge>
                <span className="text-xs font-mono text-muted-foreground">#{reservation.id.slice(0, 8).toUpperCase()}</span>
              </div>
            </CardHeader>
            <CardContent className="space-y-5 flex-1 flex flex-col justify-between">
              <div className="space-y-2">
                <h2 className="text-xl font-bold text-foreground">{reservation.customerName || 'Guest'}</h2>
                <p className="text-sm text-muted-foreground">{reservation.customerPhone || 'Not provided'}</p>
                <p className="text-sm text-muted-foreground">{reservation.courtName || 'Court reservation'}</p>
                <p className="text-sm text-muted-foreground">
                  {reservation.date} · {String(reservation.fromHour ?? 0).padStart(2, '0')}:00–{String((reservation.toHour ?? 0) + 1).padStart(2, '0')}:00
                </p>
                <div className="pt-1">
                  <Badge variant={reservation.paymentStatus === 'Approved' ? 'success' : 'warning'}>
                    {reservation.paymentStatus || 'Pending'}
                  </Badge>
                </div>
              </div>
              <Button
                variant="default"
                className="w-full h-11 font-semibold"
                onClick={checkIn}
                disabled={loading || reservation.status === 'CheckedIn' || reservation.status !== 'Confirmed'}
              >
                <CheckCircle2 className="mr-2 w-4 h-4" />
                {reservation.status === 'CheckedIn' ? 'Already checked in' : 'Confirm check-in'}
              </Button>
            </CardContent>
          </Card>
        ) : (
          <Card className="flex flex-col items-center justify-center p-8 text-center">
            <div className="w-12 h-12 rounded-2xl bg-emerald-500/12 border border-emerald-500/25 flex items-center justify-center mb-3">
              <QrCode className="w-6 h-6 text-emerald-500" />
            </div>
            <h3 className="text-base font-semibold text-foreground">Ready for verification</h3>
            <p className="text-xs text-muted-foreground mt-1 max-w-xs">
              Scan a player QR pass or enter the booking code to inspect reservation details and confirm check-in.
            </p>
          </Card>
        )}
      </div>

      {/* Camera QR Scanner Dialog */}
      <Dialog open={scannerOpen} onOpenChange={open => { if (!open) void closeScannerModal(); }}>
        <DialogContent className="sm:max-w-md">
          <DialogHeader>
            <DialogTitle className="flex items-center gap-2 text-emerald-500">
              <Camera className="w-5 h-5" /> Live QR Camera Scanner
            </DialogTitle>
            <DialogDescription>
              Point your camera at the customer's booking QR code.
            </DialogDescription>
          </DialogHeader>
          <div className="py-2">
            {cameraError ? (
              <div className="p-4 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-400 text-sm flex flex-col items-center gap-2 text-center">
                <AlertCircle className="w-6 h-6" />
                <p>{cameraError}</p>
              </div>
            ) : (
              <div className="overflow-hidden rounded-xl border border-emerald-500/50 bg-black min-h-[300px] flex items-center justify-center relative">
                <div id="qr-reader-canvas" className="w-full" />
              </div>
            )}
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => void closeScannerModal()}>
              <X className="w-4 h-4 mr-1" /> Close Camera
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
      </div>
    </PageMotion>
  </AppLayout>;
}
