import type { ReactNode } from 'react';
import { DollarSign, X } from 'lucide-react';
import { Badge } from './ui/badge';
import { Button } from './ui/button';
import { DialogClose, DialogHeader, DialogTitle } from './ui/dialog';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from './ui/table';
import {
  downloadCourtsReport,
  downloadExcelReport,
  downloadPdfReport,
  type ReportReservation,
} from '@/lib/report-export';

export type ModalReservationRow = {
  id: string;
  customer: string;
  court: string;
  date: string;
  time: string;
  status: string;
  amount: number;
};

export type ModalCourtRow = {
  id: string;
  name: string;
  place: string;
  sportType?: string;
  price: number;
  paymentPhone?: string;
};

interface DetailsModalBodyProps {
  title: string;
  icon?: ReactNode;
  reservations?: ModalReservationRow[];
  courts?: ModalCourtRow[];
}

function parseHoursFromSlot(time: string): { fromHour: number; toHour: number } {
  const match = time.match(/(\d{1,2})\D+(\d{1,2})/);
  if (!match) return { fromHour: 0, toHour: 0 };
  return { fromHour: Number(match[1]) || 0, toHour: Number(match[2]) || 0 };
}

function toReportReservations(rows: ModalReservationRow[]): ReportReservation[] {
  return rows.map((res) => {
    const { fromHour, toHour } = parseHoursFromSlot(res.time);
    return {
      id: res.id,
      customerName: res.customer,
      courtName: res.court,
      date: res.date,
      fromHour,
      toHour,
      status: res.status,
      paymentStatus: res.status,
      price: res.amount,
    };
  });
}

function statusBadgeVariant(status: string): 'success' | 'warning' | 'destructive' | 'secondary' {
  const normalized = status.toLowerCase();
  if (normalized.includes('confirm') || normalized.includes('check')) return 'success';
  if (normalized.includes('cancel') || normalized.includes('reject') || normalized.includes('refund')) {
    return 'destructive';
  }
  if (normalized.includes('wait') || normalized.includes('pend') || normalized.includes('hold') || normalized.includes('held')) {
    return 'warning';
  }
  return 'secondary';
}

function initialForName(name: string): string {
  const trimmed = name.trim();
  return trimmed ? trimmed[0].toUpperCase() : 'G';
}

export function DetailsModalBody({
  title,
  icon,
  reservations = [],
  courts,
}: DetailsModalBodyProps) {
  const isCourts = Array.isArray(courts);
  const totalAmount = reservations.reduce((sum, item) => sum + (Number(item.amount) || 0), 0);

  let confirmedCount = 0;
  let awaitingCount = 0;
  let rejectedCount = 0;

  for (const res of reservations) {
    const variant = statusBadgeVariant(res.status);
    if (variant === 'success') confirmedCount += 1;
    else if (variant === 'warning') awaitingCount += 1;
    else if (variant === 'destructive') rejectedCount += 1;
  }

  const exportRows = () => toReportReservations(reservations);

  return (
    <>
      <DialogHeader className="space-y-0">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="flex items-center gap-3 min-w-0">
            <div className="h-10 w-10 rounded-xl bg-emerald-500/15 border border-emerald-500/25 text-emerald-600 dark:text-emerald-400 flex items-center justify-center shrink-0">
              {icon ?? <DollarSign className="h-5 w-5" />}
            </div>
            <div className="min-w-0">
              <DialogTitle className="text-lg font-bold tracking-tight truncate">
                {title}
              </DialogTitle>
              <p className="text-xs text-muted-foreground mt-0.5 tabular-nums">
                {isCourts
                  ? `${courts.length} courts registered`
                  : `${reservations.length} records · Total EGP ${totalAmount.toLocaleString()}`}
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2 flex-wrap">
            {!isCourts && reservations.length > 0 && (
              <>
                {confirmedCount > 0 && (
                  <Badge variant="success" className="text-[11px] px-2.5 py-0.5">
                    {confirmedCount} Confirmed
                  </Badge>
                )}
                {awaitingCount > 0 && (
                  <Badge variant="warning" className="text-[11px] px-2.5 py-0.5">
                    {awaitingCount} Awaiting
                  </Badge>
                )}
                {rejectedCount > 0 && (
                  <Badge variant="destructive" className="text-[11px] px-2.5 py-0.5">
                    {rejectedCount} Rejected / Cancelled
                  </Badge>
                )}
              </>
            )}

            <DialogClose asChild>
              <button
                type="button"
                aria-label="Close modal"
                className="h-8 w-8 rounded-full border border-border/60 dark:border-white/12 bg-background/50 dark:bg-white/[0.06] text-muted-foreground hover:text-foreground hover:bg-muted/70 flex items-center justify-center transition-colors cursor-pointer"
              >
                <X className="h-4 w-4" />
              </button>
            </DialogClose>
          </div>
        </div>
      </DialogHeader>

      <div className="flex-1 overflow-auto border rounded-xl mt-3">
        {isCourts ? (
          courts.length === 0 ? (
            <div className="py-12 text-center text-muted-foreground text-sm">
              No courts registered in the system.
            </div>
          ) : (
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Court Name</TableHead>
                  <TableHead>Sport</TableHead>
                  <TableHead>Location</TableHead>
                  <TableHead>Hourly Rate</TableHead>
                  <TableHead>Payment Phone</TableHead>
                  <TableHead className="text-right">Status</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {courts.map((court) => (
                  <TableRow key={court.id}>
                    <TableCell className="font-semibold text-foreground">{court.name}</TableCell>
                    <TableCell>
                      <Badge variant="success">{court.sportType || 'Football'}</Badge>
                    </TableCell>
                    <TableCell className="text-muted-foreground">{court.place}</TableCell>
                    <TableCell className="font-medium text-emerald-600 dark:text-emerald-400">
                      EGP {court.price}/hr
                    </TableCell>
                    <TableCell className="text-muted-foreground">{court.paymentPhone || '—'}</TableCell>
                    <TableCell className="text-right">
                      <Badge variant="success">Available</Badge>
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          )
        ) : reservations.length === 0 ? (
          <div className="py-12 text-center text-muted-foreground text-sm">
            No records for this metric under the current filters.
          </div>
        ) : (
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>ID</TableHead>
                <TableHead>Customer</TableHead>
                <TableHead>Court</TableHead>
                <TableHead>Date &amp; Time</TableHead>
                <TableHead>Status</TableHead>
                <TableHead className="text-right">Amount</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {reservations.map((res) => (
                <TableRow key={res.id}>
                  <TableCell className="font-mono text-xs text-muted-foreground whitespace-nowrap">
                    {res.id.slice(0, 8)}
                  </TableCell>
                  <TableCell className="font-medium whitespace-nowrap">
                    <div className="flex items-center gap-2.5">
                      <span className="h-6 w-6 rounded-full bg-emerald-500/18 text-emerald-700 dark:text-emerald-300 border border-emerald-500/25 flex items-center justify-center text-[11px] font-bold shrink-0">
                        {initialForName(res.customer)}
                      </span>
                      <span>{res.customer}</span>
                    </div>
                  </TableCell>
                  <TableCell className="max-w-[200px] truncate" dir="auto">
                    {res.court}
                  </TableCell>
                  <TableCell className="whitespace-nowrap text-xs text-muted-foreground tabular-nums">
                    {res.date} • {res.time}
                  </TableCell>
                  <TableCell>
                    <Badge variant={statusBadgeVariant(res.status)}>{res.status}</Badge>
                  </TableCell>
                  <TableCell className="text-right font-semibold tabular-nums whitespace-nowrap">
                    EGP {Number(res.amount || 0).toLocaleString()}
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        )}
      </div>

      <div className="pt-3 flex items-center justify-end gap-2.5 flex-wrap">
        {isCourts ? (
          <Button
            size="sm"
            variant="outline"
            className="rounded-xl px-4 h-9"
            disabled={courts.length === 0}
            onClick={() => downloadCourtsReport(courts, [])}
          >
            Export Excel
          </Button>
        ) : (
          <>
            <Button
              size="sm"
              variant="outline"
              className="rounded-xl px-4 h-9"
              disabled={reservations.length === 0}
              onClick={() => downloadExcelReport(exportRows())}
            >
              Export Excel
            </Button>
            <Button
              size="sm"
              variant="outline"
              className="rounded-xl px-4 h-9"
              disabled={reservations.length === 0}
              onClick={() => downloadPdfReport(exportRows())}
            >
              Export PDF
            </Button>
          </>
        )}

        <DialogClose asChild>
          <Button size="sm" variant="default" className="rounded-xl px-5 h-9 font-semibold">
            Close
          </Button>
        </DialogClose>
      </div>
    </>
  );
}
