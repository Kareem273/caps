import { useEffect, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { Check, Download, RefreshCw, X } from 'lucide-react';
import { apiAdmin, apiGet, type ApiRefund, type ApiReservation } from '@/lib/yalla-api';
import { downloadRefundsReport } from '@/lib/report-export';
import { PageMotion } from '@/components/page-motion';

export default function Refunds() {
  const [refundRequests, setRefundRequests] = useState<ApiReservation[]>([]);
  const [refunds, setRefunds] = useState<ApiRefund[]>([]);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [actionLoadingId, setActionLoadingId] = useState<string | null>(null);

  const loadData = async () => {
    setError('');
    setLoading(true);
    try {
      const [requestsData, historyData] = await Promise.all([
        apiGet<ApiReservation[]>('/admin/refund-requests'),
        apiGet<ApiRefund[]>('/admin/refunds'),
      ]);
      setRefundRequests(requestsData);
      setRefunds(historyData);
      sessionStorage.setItem('yalla-pending-refund-requests', String(requestsData.length));
      window.dispatchEvent(new CustomEvent('yalla-refund-request-count', { detail: requestsData.length }));
    } catch {
      setError('Could not load refund data from the API.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void loadData();
  }, []);

  const handleApproveRefund = async (id: string) => {
    setActionLoadingId(id);
    try {
      await apiAdmin(`/admin/reservations/${id}/refund/approve`, 'POST', { reason: 'Approved by admin' });
      await loadData();
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Failed to approve refund.');
    } finally {
      setActionLoadingId(null);
    }
  };

  const handleRejectRefund = async (id: string) => {
    setActionLoadingId(id);
    try {
      await apiAdmin(`/admin/reservations/${id}/refund/reject`, 'POST', { reason: 'Rejected by admin' });
      await loadData();
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Failed to reject refund.');
    } finally {
      setActionLoadingId(null);
    }
  };

  return (
    <AppLayout>
      <PageMotion loading={loading}>
      <div className="flex flex-col gap-5">
        <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
          <div>
            <h1 className="text-2xl sm:text-3xl font-bold tracking-tight text-foreground">Refunds</h1>
          </div>
          <div className="flex gap-2">
            <Button variant="outline" size="sm" onClick={loadData} disabled={loading}>
              <RefreshCw className={`mr-1.5 w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} /> Refresh
            </Button>
            <Button variant="default" size="sm" onClick={() => downloadRefundsReport(refunds)} disabled={loading || refunds.length === 0}>
              <Download className="mr-1.5 w-3.5 h-3.5" /> Excel
            </Button>
          </div>
        </div>

        {error && <p className="text-sm text-rose-500">{error}</p>}

        {/* 1. Pending Requests Card */}
        <Card>
          <CardHeader className="pb-3">
            <div className="flex items-center justify-between gap-2">
              <CardTitle className="text-base font-semibold">Pending requests</CardTitle>
              {refundRequests.length > 0 && (
                <Badge variant="warning">{refundRequests.length} Pending</Badge>
              )}
            </div>
          </CardHeader>
          <CardContent className="space-y-2.5 pt-0">
            {refundRequests.length === 0 ? (
              <div className="py-10 text-center text-muted-foreground text-sm">
                No pending refund requests awaiting review.
              </div>
            ) : (
              refundRequests.map(req => (
                <div
                  key={req.id}
                  className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 rounded-2xl border border-border/50 dark:border-white/[0.08] bg-card/50 dark:bg-white/[0.03] px-4 py-3.5"
                >
                  <div className="min-w-0">
                    <p className="text-sm font-semibold text-foreground truncate">
                      #{req.id.slice(0, 6).toUpperCase()} · {req.customerName || 'Guest'}
                    </p>
                    <p className="text-xs text-muted-foreground mt-0.5 truncate">
                      EGP {req.price.toFixed(0)} · {req.rejectionReason || `${req.courtName || 'Court'} · ${req.date}`}
                    </p>
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <Button
                      size="sm"
                      variant="default"
                      className="h-9 px-4"
                      onClick={() => handleApproveRefund(req.id)}
                      disabled={actionLoadingId === req.id}
                    >
                      Approve Refund
                    </Button>
                    <Button
                      size="sm"
                      variant="destructive"
                      className="h-9 px-4"
                      onClick={() => handleRejectRefund(req.id)}
                      disabled={actionLoadingId === req.id}
                    >
                      Reject Refund
                    </Button>
                  </div>
                </div>
              ))
            )}
          </CardContent>
        </Card>

        {/* 2. Completed Refunds Card */}
        <Card>
          <CardHeader className="pb-2">
            <div className="flex items-center justify-between">
              <CardTitle className="text-base font-semibold">Completed refunds</CardTitle>
              <Badge variant="secondary">{refunds.length}</Badge>
            </div>
          </CardHeader>
          <CardContent className="p-0">
            {refunds.length === 0 ? (
              <div className="py-14 text-center text-muted-foreground text-sm">No processed refunds recorded yet.</div>
            ) : (
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead className="text-[11px] uppercase tracking-wider">ID</TableHead>
                    <TableHead className="text-[11px] uppercase tracking-wider">Customer</TableHead>
                    <TableHead className="text-[11px] uppercase tracking-wider">Slot</TableHead>
                    <TableHead className="text-[11px] uppercase tracking-wider">Amount</TableHead>
                    <TableHead className="text-right text-[11px] uppercase tracking-wider">Status</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {refunds.map(refund => (
                    <TableRow key={refund.id}>
                      <TableCell className="font-mono text-xs text-muted-foreground">#{refund.reservationId.slice(0, 6).toUpperCase()}</TableCell>
                      <TableCell className="font-medium">{refund.customerName || 'Guest'}</TableCell>
                      <TableCell className="text-xs text-muted-foreground whitespace-nowrap">
                        {refund.courtName || 'Court'} · {refund.date}
                      </TableCell>
                      <TableCell className="font-medium">EGP {refund.amount.toFixed(0)}</TableCell>
                      <TableCell className="text-right">
                        <Badge variant="destructive">Refunded</Badge>
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            )}
          </CardContent>
        </Card>
      </div>
      </PageMotion>
    </AppLayout>
  );
}
