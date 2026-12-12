import { useEffect, useMemo, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { PageMotion } from '@/components/page-motion';
import { Check, Eye, RefreshCw, Trophy, X } from 'lucide-react';
import {
  apiAdmin,
  apiGet,
  openProtectedMedia,
  type ApiFriendlyTournament,
  type ApiTournamentTeam,
} from '@/lib/yalla-api';

function teamStatusBadge(status: string, paymentStatus: string) {
  if (status === 'Approved' || paymentStatus === 'Approved') {
    return <Badge className="bg-emerald-500/15 text-emerald-400 border-emerald-500/30">Approved</Badge>;
  }
  if (status === 'PendingPaymentVerification' || paymentStatus === 'PendingVerification') {
    return <Badge className="bg-amber-500/15 text-amber-400 border-amber-500/30">Pending Review</Badge>;
  }
  if (status === 'Rejected' || paymentStatus === 'Rejected') {
    return <Badge className="bg-rose-500/15 text-rose-400 border-rose-500/30">Rejected</Badge>;
  }
  return <Badge variant="outline">Awaiting Receipt</Badge>;
}

export default function Tournaments() {
  const [tournaments, setTournaments] = useState<ApiFriendlyTournament[]>([]);
  const [teams, setTeams] = useState<ApiTournamentTeam[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [actionLoadingId, setActionLoadingId] = useState<string | null>(null);

  const loadData = async () => {
    setLoading(true);
    setError('');
    try {
      const [tournamentsData, teamsData] = await Promise.all([
        apiGet<ApiFriendlyTournament[]>('/admin/tournaments'),
        apiGet<ApiTournamentTeam[]>('/admin/tournament-teams'),
      ]);
      setTournaments(tournamentsData);
      setTeams(teamsData);
    } catch {
      setError('Could not load friendly tournaments from the API.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void loadData();
  }, []);

  const tournamentMap = useMemo(() => {
    const map = new Map<string, ApiFriendlyTournament>();
    for (const t of tournaments) map.set(t.id, t);
    return map;
  }, [tournaments]);

  const handleApprove = async (teamId: string) => {
    setActionLoadingId(teamId);
    try {
      await apiAdmin(`/admin/tournament-teams/${teamId}/approve-payment`, 'POST');
      await loadData();
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Failed to approve payment.');
    } finally {
      setActionLoadingId(null);
    }
  };

  const handleReject = async (teamId: string) => {
    const reason = window.prompt('Reason for rejecting this receipt:', 'Unclear or invalid receipt');
    if (!reason) return;
    setActionLoadingId(teamId);
    try {
      await apiAdmin(`/admin/tournament-teams/${teamId}/reject-payment`, 'POST', { reason });
      await loadData();
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Failed to reject payment.');
    } finally {
      setActionLoadingId(null);
    }
  };

  const handleApproveActivation = async (tournamentId: string) => {
    setActionLoadingId(tournamentId);
    try {
      await apiAdmin(`/admin/tournaments/${tournamentId}/approve-activation`, 'POST');
      await loadData();
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Failed to approve activation.');
    } finally {
      setActionLoadingId(null);
    }
  };

  const handleRejectActivation = async (tournamentId: string) => {
    const reason = window.prompt('Reason for rejecting activation fee receipt:', 'Unclear or invalid receipt');
    if (!reason) return;
    setActionLoadingId(tournamentId);
    try {
      await apiAdmin(`/admin/tournaments/${tournamentId}/reject-activation`, 'POST', { reason });
      await loadData();
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Failed to reject activation.');
    } finally {
      setActionLoadingId(null);
    }
  };

  const handleViewReceipt = async (path?: string) => {
    if (!path) return;
    try {
      await openProtectedMedia(path);
    } catch (err) {
      alert(err instanceof Error ? err.message : 'Unable to open receipt.');
    }
  };

  return (
    <AppLayout>
      <PageMotion loading={loading}>
        <div className="flex flex-col gap-5">
          <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
            <div className="flex items-center gap-2.5">
              <Trophy className="h-6 w-6 text-emerald-400" />
              <h1 className="text-2xl sm:text-3xl font-bold tracking-tight text-foreground">
                Friendly Tournaments
              </h1>
            </div>
            <Button variant="outline" size="sm" onClick={loadData} disabled={loading}>
              <RefreshCw className={`mr-1.5 w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
              Refresh
            </Button>
          </div>

          {error && <p className="text-sm text-rose-500">{error}</p>}

          {/* Active Friendly Tournaments Summary */}
          <Card>
            <CardHeader className="pb-3">
              <CardTitle className="text-base font-semibold">
                Active Friendly Competitions ({tournaments.length})
              </CardTitle>
            </CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Competition</TableHead>
                    <TableHead>Court</TableHead>
                    <TableHead>Date & Hour</TableHead>
                    <TableHead>Teams</TableHead>
                    <TableHead>50% Share</TableHead>
                    <TableHead>Activation Fee</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead className="text-right">Activation Actions</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {tournaments.length === 0 ? (
                    <TableRow>
                      <TableCell colSpan={8} className="text-center text-muted-foreground py-6">
                        No active friendly tournaments yet.
                      </TableCell>
                    </TableRow>
                  ) : (
                    tournaments.map((t) => {
                      const actPending = t.activationPaymentStatus === 'PendingVerification';
                      const actBusy = actionLoadingId === t.id;
                      return (
                      <TableRow key={t.id}>
                        <TableCell className="font-medium">
                          {t.title}
                          <div className="text-xs text-muted-foreground">
                            {t.sportType} · {t.format} · {t.matchDays}
                          </div>
                        </TableCell>
                        <TableCell>{t.courtName}</TableCell>
                        <TableCell>
                          {t.date} · {t.fromHour}:00 - {t.toHour + 1}:00
                        </TableCell>
                        <TableCell>
                          {t.registeredTeamsCount} / {t.maxTeams}
                        </TableCell>
                        <TableCell className="font-semibold text-emerald-400">
                          EGP {t.teamShareAmount}
                          <span className="text-xs text-muted-foreground font-normal ml-1">
                            (of {t.courtBookingPrice})
                          </span>
                        </TableCell>
                        <TableCell>
                          <div className="text-xs font-semibold">EGP {t.activationFeeAmount}</div>
                          <Badge variant="outline" className="mt-0.5 text-[10px]">
                            {t.activationPaymentStatus}
                          </Badge>
                        </TableCell>
                        <TableCell>
                          <Badge variant="outline">{t.status}</Badge>
                        </TableCell>
                        <TableCell className="text-right">
                          <div className="flex justify-end gap-1.5">
                            {t.activationScreenshotUrl && (
                              <Button
                                variant="outline"
                                size="sm"
                                onClick={() => handleViewReceipt(t.activationScreenshotUrl)}
                              >
                                <Eye className="mr-1 h-3.5 w-3.5" />
                                Receipt
                              </Button>
                            )}
                            {actPending && (
                              <>
                                <Button
                                  size="sm"
                                  className="bg-emerald-600 hover:bg-emerald-700 text-white"
                                  disabled={actBusy}
                                  onClick={() => handleApproveActivation(t.id)}
                                >
                                  <Check className="mr-1 h-3.5 w-3.5" />
                                  Activate
                                </Button>
                                <Button
                                  size="sm"
                                  variant="destructive"
                                  disabled={actBusy}
                                  onClick={() => handleRejectActivation(t.id)}
                                >
                                  <X className="mr-1 h-3.5 w-3.5" />
                                  Reject
                                </Button>
                              </>
                            )}
                          </div>
                        </TableCell>
                      </TableRow>
                      );
                    })
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>

          {/* Team Registrations & 50% Payment Verification */}
          <Card>
            <CardHeader className="pb-3">
              <CardTitle className="text-base font-semibold">
                Team 50% Court Share Payments ({teams.length})
              </CardTitle>
            </CardHeader>
            <CardContent className="p-0">
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Team</TableHead>
                    <TableHead>Competition</TableHead>
                    <TableHead>Amount (50%)</TableHead>
                    <TableHead>Status</TableHead>
                    <TableHead>Receipt</TableHead>
                    <TableHead className="text-right">Actions</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {teams.length === 0 ? (
                    <TableRow>
                      <TableCell colSpan={6} className="text-center text-muted-foreground py-6">
                        No team registrations to review yet.
                      </TableCell>
                    </TableRow>
                  ) : (
                    teams.map((team) => {
                      const tournament = tournamentMap.get(team.tournamentId);
                      const isPending =
                        team.status === 'PendingPaymentVerification' ||
                        team.paymentStatus === 'PendingVerification';
                      const busy = actionLoadingId === team.id;

                      return (
                        <TableRow key={team.id}>
                          <TableCell className="font-medium">
                            {team.teamName}
                            {(team.captainName || team.captainPhone) && (
                              <div className="text-xs text-muted-foreground">
                                {[team.captainName, team.captainPhone].filter(Boolean).join(' · ')}
                              </div>
                            )}
                          </TableCell>
                          <TableCell>
                            {tournament?.title ?? 'Friendly Cup'}
                            {tournament && (
                              <div className="text-xs text-muted-foreground">
                                {tournament.courtName} · {tournament.date}
                              </div>
                            )}
                          </TableCell>
                          <TableCell className="font-semibold">EGP {team.amountDue}</TableCell>
                          <TableCell>{teamStatusBadge(team.status, team.paymentStatus)}</TableCell>
                          <TableCell>
                            {team.paymentScreenshotUrl ? (
                              <Button
                                variant="outline"
                                size="sm"
                                onClick={() => handleViewReceipt(team.paymentScreenshotUrl)}
                              >
                                <Eye className="mr-1.5 h-3.5 w-3.5" />
                                View
                              </Button>
                            ) : (
                              <span className="text-xs text-muted-foreground">Not uploaded</span>
                            )}
                          </TableCell>
                          <TableCell className="text-right">
                            {isPending ? (
                              <div className="flex justify-end gap-2">
                                <Button
                                  size="sm"
                                  className="bg-emerald-600 hover:bg-emerald-700 text-white"
                                  disabled={busy}
                                  onClick={() => handleApprove(team.id)}
                                >
                                  <Check className="mr-1 h-3.5 w-3.5" />
                                  Approve
                                </Button>
                                <Button
                                  size="sm"
                                  variant="destructive"
                                  disabled={busy}
                                  onClick={() => handleReject(team.id)}
                                >
                                  <X className="mr-1 h-3.5 w-3.5" />
                                  Reject
                                </Button>
                              </div>
                            ) : (
                              <span className="text-xs text-muted-foreground">
                                {team.trackingCode ?? '—'}
                              </span>
                            )}
                          </TableCell>
                        </TableRow>
                      );
                    })
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </div>
      </PageMotion>
    </AppLayout>
  );
}
