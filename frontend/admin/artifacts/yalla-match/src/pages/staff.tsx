import { type FormEvent, useCallback, useEffect, useState } from 'react';
import { AppLayout } from '@/components/layout';
import { PageMotion } from '@/components/page-motion';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { Building2, Plus, ShieldCheck, UserPlus, UserX } from 'lucide-react';
import {
  assignVenueStaff,
  createVenue,
  fetchVenueStaff,
  revokeVenueStaff,
  type ApiVenueStaff,
} from '@/lib/yalla-api';
import { useRbac } from '@/context/rbac-context';

export default function StaffManagement() {
  const { venues, permissions, refreshAuth } = useRbac();
  const [selectedVenueId, setSelectedVenueId] = useState<string>('');
  const [staff, setStaff] = useState<ApiVenueStaff[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const [newVenueOpen, setNewVenueOpen] = useState(false);
  const [venueName, setVenueName] = useState('');
  const [venuePlace, setVenuePlace] = useState('');

  const [staffOpen, setStaffOpen] = useState(false);
  const [staffEmail, setStaffEmail] = useState('');
  const [staffPassword, setStaffPassword] = useState('');
  const [staffRole, setStaffRole] = useState('ReceptionStaff');
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!selectedVenueId && venues.length > 0) {
      setSelectedVenueId(venues[0].venueId);
    }
  }, [venues, selectedVenueId]);

  const loadStaff = useCallback(async () => {
    if (!selectedVenueId || !permissions.canManageStaff) {
      setStaff([]);
      setLoading(false);
      return;
    }

    setLoading(true);
    setError('');
    try {
      const list = await fetchVenueStaff(selectedVenueId);
      setStaff(list);
    } catch {
      setError('Unable to load venue staff memberships.');
    } finally {
      setLoading(false);
    }
  }, [selectedVenueId, permissions.canManageStaff]);

  useEffect(() => {
    void loadStaff();
  }, [loadStaff]);

  const handleCreateVenue = async (e: FormEvent) => {
    e.preventDefault();
    if (!venueName.trim()) return;
    setSaving(true);
    setError('');
    try {
      const created = await createVenue({ name: venueName.trim(), place: venuePlace.trim() || undefined });
      await refreshAuth();
      setSelectedVenueId(created.venueId);
      setVenueName('');
      setVenuePlace('');
      setNewVenueOpen(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not create venue.');
    } finally {
      setSaving(false);
    }
  };

  const handleAssignStaff = async (e: FormEvent) => {
    e.preventDefault();
    if (!selectedVenueId || !staffEmail.trim()) return;
    setSaving(true);
    setError('');
    try {
      await assignVenueStaff(selectedVenueId, {
        email: staffEmail.trim(),
        password: staffPassword || undefined,
        venueRole: staffRole,
      });
      setStaffEmail('');
      setStaffPassword('');
      setStaffRole('ReceptionStaff');
      setStaffOpen(false);
      await loadStaff();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not assign staff account.');
    } finally {
      setSaving(false);
    }
  };

  const handleRevoke = async (member: ApiVenueStaff) => {
    if (!selectedVenueId) return;
    setError('');
    try {
      await revokeVenueStaff(selectedVenueId, member.adminId);
      await loadStaff();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not revoke staff member.');
    }
  };

  return (
    <AppLayout>
      <PageMotion loading={loading}>
        <div className="flex flex-col gap-6">
          <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
            <div>
              <h1 className="text-3xl font-bold tracking-tight text-foreground">Venues &amp; Staff</h1>
              <p className="text-muted-foreground mt-1">
                Manage your court facilities and assign scoped accounts for reception, managers, and auditors.
              </p>
            </div>
            <div className="flex gap-2">
              <Button variant="outline" onClick={() => setNewVenueOpen(true)}>
                <Plus className="mr-2 w-4 h-4" />
                New Venue
              </Button>
              {permissions.canManageStaff && selectedVenueId && (
                <Button variant="default" size="sm" onClick={() => setStaffOpen(true)}>
                  <UserPlus className="mr-1.5 w-3.5 h-3.5" />
                  Add Staff Account
                </Button>
              )}
            </div>
          </div>

          {error && <p className="text-sm text-destructive">{error}</p>}

          <div className="grid gap-4 md:grid-cols-3">
            {venues.map((v) => (
              <Card
                key={v.venueId}
                onClick={() => setSelectedVenueId(v.venueId)}
                className={`cursor-pointer transition-colors ${
                  selectedVenueId === v.venueId ? 'border-emerald-500 ring-1 ring-emerald-500/40' : ''
                }`}
              >
                <CardHeader className="pb-2">
                  <div className="flex items-center justify-between gap-2">
                    <CardTitle className="text-base flex items-center gap-2">
                      <Building2 className="w-4 h-4 text-emerald-500" />
                      {v.name}
                    </CardTitle>
                    <Badge variant="secondary">{v.role}</Badge>
                  </div>
                  <CardDescription>{v.place || v.timeZoneId}</CardDescription>
                </CardHeader>
              </Card>
            ))}
          </div>

          <Card>
            <CardHeader className="border-b">
              <CardTitle className="text-base flex items-center gap-2">
                <ShieldCheck className="w-4 h-4 text-emerald-500" />
                Assigned Staff Accounts
              </CardTitle>
            </CardHeader>
            <CardContent className="p-0">
              {!permissions.canManageStaff ? (
                <div className="py-12 text-center text-muted-foreground text-sm">
                  Only Venue Owners can manage staff accounts for this facility.
                </div>
              ) : staff.length === 0 ? (
                <div className="py-12 text-center text-muted-foreground text-sm">
                  No staff memberships recorded yet.
                </div>
              ) : (
                <Table>
                  <TableHeader>
                    <TableRow>
                      <TableHead>Staff Email</TableHead>
                      <TableHead>Venue Role</TableHead>
                      <TableHead>Status</TableHead>
                      <TableHead className="text-right">Action</TableHead>
                    </TableRow>
                  </TableHeader>
                  <TableBody>
                    {staff.map((m) => (
                      <TableRow key={m.membershipId}>
                        <TableCell className="font-medium">{m.email}</TableCell>
                        <TableCell>
                          <Badge variant="outline">{m.venueRole}</Badge>
                        </TableCell>
                        <TableCell>
                          <Badge variant={m.isActive ? 'default' : 'destructive'}>
                            {m.isActive ? 'Active' : 'Revoked'}
                          </Badge>
                        </TableCell>
                        <TableCell className="text-right">
                          {m.isActive && m.venueRole !== 'Owner' && (
                            <Button
                              size="sm"
                              variant="destructive"
                              onClick={() => void handleRevoke(m)}
                            >
                              <UserX className="w-3.5 h-3.5 mr-1" />
                              Revoke
                            </Button>
                          )}
                        </TableCell>
                      </TableRow>
                    ))}
                  </TableBody>
                </Table>
              )}
            </CardContent>
          </Card>

          <Dialog open={newVenueOpen} onOpenChange={setNewVenueOpen}>
            <DialogContent>
              <DialogHeader>
                <DialogTitle>Create Venue / Branch</DialogTitle>
                <DialogDescription>Group multiple courts under one facility and staff team.</DialogDescription>
              </DialogHeader>
              <form onSubmit={handleCreateVenue} className="grid gap-4">
                <div className="grid gap-2">
                  <Label htmlFor="venue-name">Venue Name</Label>
                  <Input id="venue-name" value={venueName} onChange={(e) => setVenueName(e.target.value)} required />
                </div>
                <div className="grid gap-2">
                  <Label htmlFor="venue-place">Location / District</Label>
                  <Input id="venue-place" value={venuePlace} onChange={(e) => setVenuePlace(e.target.value)} />
                </div>
                <DialogFooter>
                  <Button type="button" variant="outline" onClick={() => setNewVenueOpen(false)}>Cancel</Button>
                  <Button type="submit" disabled={saving}>{saving ? 'Creating...' : 'Create Venue'}</Button>
                </DialogFooter>
              </form>
            </DialogContent>
          </Dialog>

          <Dialog open={staffOpen} onOpenChange={setStaffOpen}>
            <DialogContent>
              <DialogHeader>
                <DialogTitle>Add or Update Venue Staff</DialogTitle>
                <DialogDescription>Provision a staff login scoped exclusively to this venue.</DialogDescription>
              </DialogHeader>
              <form onSubmit={handleAssignStaff} className="grid gap-4">
                <div className="grid gap-2">
                  <Label htmlFor="staff-email">Email</Label>
                  <Input id="staff-email" type="email" value={staffEmail} onChange={(e) => setStaffEmail(e.target.value)} required />
                </div>
                <div className="grid gap-2">
                  <Label htmlFor="staff-password">Initial Password (min 8 chars for new account)</Label>
                  <Input id="staff-password" type="password" value={staffPassword} onChange={(e) => setStaffPassword(e.target.value)} />
                </div>
                <div className="grid gap-2">
                  <Label>Role</Label>
                  <Select value={staffRole} onValueChange={setStaffRole}>
                    <SelectTrigger><SelectValue /></SelectTrigger>
                    <SelectContent>
                      <SelectItem value="Manager">Manager (Full Operations)</SelectItem>
                      <SelectItem value="ReceptionStaff">Reception Staff (Slots &amp; QR Check-In)</SelectItem>
                      <SelectItem value="FinancialAuditor">Financial Auditor (Payments &amp; Refunds)</SelectItem>
                      <SelectItem value="Scorer">Tournament Scorer</SelectItem>
                    </SelectContent>
                  </Select>
                </div>
                <DialogFooter>
                  <Button type="button" variant="outline" onClick={() => setStaffOpen(false)}>Cancel</Button>
                  <Button type="submit" disabled={saving}>{saving ? 'Saving...' : 'Assign Staff'}</Button>
                </DialogFooter>
              </form>
            </DialogContent>
          </Dialog>
        </div>
      </PageMotion>
    </AppLayout>
  );
}
