import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { fetchAuthMe, getValidToken, type ApiVenueSummary } from '@/lib/yalla-api';

export type UserRole = 'SUPER_ADMIN' | 'OWNER' | 'MANAGER' | 'RECEPTIONIST' | 'FINANCIAL_AUDITOR';

export interface RolePermissions {
  canViewFinancials: boolean;
  canVerifyPayments: boolean;
  canManageSlots: boolean;
  canCheckInPlayers: boolean;
  canManageCourts: boolean;
  canManageStaff: boolean;
  canExportReports: boolean;
}

interface RbacContextType {
  role: UserRole;
  venues: ApiVenueSummary[];
  permissions: RolePermissions;
  roleLabels: Record<UserRole, { ar: string; en: string }>;
  refreshAuth: () => Promise<void>;
}

function mapPlatformOrVenueRole(platformRole: string, venues: ApiVenueSummary[]): UserRole {
  if (platformRole === 'SuperAdmin') return 'SUPER_ADMIN';
  const primary = venues[0]?.role;
  switch (primary) {
    case 'Owner':
      return 'OWNER';
    case 'Manager':
      return 'MANAGER';
    case 'ReceptionStaff':
      return 'RECEPTIONIST';
    case 'FinancialAuditor':
      return 'FINANCIAL_AUDITOR';
    default:
      return platformRole === 'CourtOwner' ? 'OWNER' : 'MANAGER';
  }
}

function buildPermissions(serverPerms: string[], platformRole: string): RolePermissions {
  if (platformRole === 'SuperAdmin') {
    return {
      canViewFinancials: true,
      canVerifyPayments: true,
      canManageSlots: true,
      canCheckInPlayers: true,
      canManageCourts: true,
      canManageStaff: true,
      canExportReports: true,
    };
  }

  const has = (name: string) => serverPerms.includes(name);
  return {
    canViewFinancials: has('ViewFinancials'),
    canVerifyPayments: has('VerifyPayments'),
    canManageSlots: has('ManageSlots'),
    canCheckInPlayers: has('CheckInPlayers'),
    canManageCourts: has('ManageCourts'),
    canManageStaff: has('ManageStaff'),
    canExportReports: has('ExportReports'),
  };
}

const RbacContext = createContext<RbacContextType | undefined>(undefined);

export function RbacProvider({ children }: { children: React.ReactNode }) {
  const [platformRole, setPlatformRole] = useState<string>(() => localStorage.getItem('yalla-admin-role') || 'Admin');
  const [venues, setVenues] = useState<ApiVenueSummary[]>(() => {
    try {
      return JSON.parse(localStorage.getItem('yalla-admin-venues') || '[]');
    } catch {
      return [];
    }
  });
  const [serverPerms, setServerPerms] = useState<string[]>(() => {
    try {
      return JSON.parse(localStorage.getItem('yalla-admin-permissions') || '[]');
    } catch {
      return [];
    }
  });

  const refreshAuth = useCallback(async () => {
    if (!getValidToken()) return;
    try {
      const me = await fetchAuthMe();
      setPlatformRole(me.role);
      setVenues(me.venues);
      setServerPerms(me.permissions);
    } catch {
      // Handled by apiGet 401 redirect when expired
    }
  }, []);

  useEffect(() => {
    void refreshAuth();
  }, [refreshAuth]);

  const roleLabels: Record<UserRole, { ar: string; en: string }> = {
    SUPER_ADMIN: { ar: 'مدير النظام (Super Admin)', en: 'Super Admin' },
    OWNER: { ar: 'مالك المنشأة (Venue Owner)', en: 'Venue Owner' },
    MANAGER: { ar: 'مدير المنشأة (Manager)', en: 'Venue Manager' },
    RECEPTIONIST: { ar: 'موظف الاستقبال (Receptionist)', en: 'Reception Staff' },
    FINANCIAL_AUDITOR: { ar: 'المدقق المالي (Auditor)', en: 'Financial Auditor' },
  };

  const role = mapPlatformOrVenueRole(platformRole, venues);
  const permissions = buildPermissions(serverPerms, platformRole);

  return (
    <RbacContext.Provider
      value={{
        role,
        venues,
        permissions,
        roleLabels,
        refreshAuth,
      }}
    >
      {children}
    </RbacContext.Provider>
  );
}

export function useRbac() {
  const context = useContext(RbacContext);
  if (!context) {
    throw new Error('useRbac must be used within an RbacProvider');
  }
  return context;
}
