const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:5000/api';

export type ApiReservation = {
  id: string; courtId: string; courtName?: string; customerName?: string; customerPhone?: string;
  date: string; fromHour: number; toHour: number; price: number; source?: string; status: string; paymentStatus: string;
  qrToken?: string; paymentScreenshotUrl?: string; createdAtUtc: string; rejectionReason?: string;
};

export type ApiRefund = {
  id: string; reservationId: string; courtName?: string; customerName?: string; customerPhone?: string;
  date: string; fromHour: number; toHour: number; amount: number; reason?: string; refundedAtUtc: string;
};

export type ApiCourt = {
  id: string; venueId?: string; name: string; place: string; sportType?: string;
  price: number; locationUrl?: string; paymentPhone?: string; ownerId?: string;
};

export type ApiVenueSummary = {
  venueId: string;
  ownerAdminId: string;
  name: string;
  place?: string;
  timeZoneId: string;
  role: string;
  permissions: string[];
  isActive: boolean;
};

export type ApiVenueStaff = {
  membershipId: string;
  venueId: string;
  adminId: string;
  email: string;
  venueRole: string;
  isActive: boolean;
  createdAtUtc: string;
};

export type ApiDashboardSummary = { activeCourts: number; blockedSlots: number };
export type ApiDashboardOverview = {
  reservations: ApiReservation[];
  courts: ApiCourt[];
  refunds: ApiRefund[];
  summary: ApiDashboardSummary;
  pendingRefundRequestsCount: number;
};

export function getValidToken(): string | null {
  const token = localStorage.getItem('yalla-admin-token');
  if (!token || token === 'undefined' || token === 'null') {
    localStorage.removeItem('yalla-admin-token');
    return null;
  }
  return token;
}

function handle401Unauthorized() {
  localStorage.removeItem('yalla-admin-token');
  localStorage.removeItem('yalla-admin-email');
  localStorage.removeItem('yalla-admin-role');
  localStorage.removeItem('yalla-admin-venues');
  localStorage.removeItem('yalla-admin-permissions');
  if (window.location.pathname !== '/') {
    window.location.assign('/');
  }
}

export async function login(email: string, password: string) {
  const response = await fetch(`${API_URL}/auth/admin/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: email.trim(), password })
  });

  if (!response.ok) {
    let errorMsg = 'Invalid email or password';
    try {
      const data = await response.json();
      errorMsg = data.message || errorMsg;
    } catch (_) {}
    throw new Error(errorMsg);
  }

  const data = await response.json();
  const token = data.token || data.Token;
  const userEmail = data.email || data.Email || email;
  const role = data.role || data.Role || 'Admin';
  const venues = (data.venues || []) as ApiVenueSummary[];
  const permissions = (data.permissions || []) as string[];
  if (!token) throw new Error('No auth token received from server');

  localStorage.setItem('yalla-admin-role', role);
  localStorage.setItem('yalla-admin-venues', JSON.stringify(venues));
  localStorage.setItem('yalla-admin-permissions', JSON.stringify(permissions));
  return { token: token as string, email: userEmail as string, role: role as string, venues, permissions };
}

export async function fetchAuthMe() {
  const data = await apiGet<{ id: string; email: string; role: string; venues: ApiVenueSummary[]; permissions: string[] }>('/auth/me');
  localStorage.setItem('yalla-admin-role', data.role);
  localStorage.setItem('yalla-admin-venues', JSON.stringify(data.venues));
  localStorage.setItem('yalla-admin-permissions', JSON.stringify(data.permissions));
  return data;
}

export const fetchVenues = () => apiGet<ApiVenueSummary[]>('/venues');
export const createVenue = (body: { name: string; place?: string; timeZoneId?: string }) =>
  apiAdmin<ApiVenueSummary>('/venues', 'POST', body);
export const fetchVenueStaff = (venueId: string) => apiGet<ApiVenueStaff[]>(`/venues/${venueId}/staff`);
export const assignVenueStaff = (venueId: string, body: { email: string; password?: string; venueRole: string }) =>
  apiAdmin<ApiVenueStaff>(`/venues/${venueId}/staff`, 'POST', body);
export const revokeVenueStaff = (venueId: string, adminId: string) =>
  apiAdmin<void>(`/venues/${venueId}/staff/${adminId}`, 'DELETE');

const _getCache = new Map<string, { data: unknown; expiresAt: number }>();
const _inFlightGets = new Map<string, Promise<unknown>>();
const GET_CACHE_TTL_MS = 30_000;

export function clearAdminApiCache() {
  _getCache.clear();
  _inFlightGets.clear();
}

export async function apiGet<T>(path: string, forceRefresh = false): Promise<T> {
  const token = getValidToken();
  const key = `${token ?? ''}|${path}`;

  if (!forceRefresh) {
    const cached = _getCache.get(key);
    if (cached && cached.expiresAt > Date.now()) {
      return cached.data as T;
    }
    const existing = _inFlightGets.get(key);
    if (existing) return existing as Promise<T>;
  }

  const req = (async () => {
    const response = await fetch(`${API_URL}${path}`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {}
    });

    if (response.status === 401) {
      handle401Unauthorized();
      throw new Error('Unauthorized');
    }

    if (!response.ok) throw new Error('Unable to load data');
    const json = (await response.json()) as T;
    _getCache.set(key, { data: json, expiresAt: Date.now() + GET_CACHE_TTL_MS });
    return json;
  })().finally(() => {
    _inFlightGets.delete(key);
  });

  _inFlightGets.set(key, req);
  return req;
}

export async function apiAdmin<T>(path: string, method: 'POST' | 'PUT' | 'DELETE', body?: unknown): Promise<T> {
  const token = getValidToken();
  const response = await fetch(`${API_URL}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {})
    },
    body: body === undefined ? undefined : JSON.stringify(body)
  });

  if (response.status === 401) {
    handle401Unauthorized();
    throw new Error('Unauthorized');
  }

  if (!response.ok) throw new Error((await response.text()) || 'Request failed');
  clearAdminApiCache();
  return response.status === 204 ? (undefined as T) : (response.json() as Promise<T>);
}

export async function apiAdminForm<T>(path: string, form: FormData, method: 'POST' | 'PUT' = 'POST'): Promise<T> {
  const token = getValidToken();
  const response = await fetch(`${API_URL}${path}`, {
    method,
    headers: token ? { Authorization: `Bearer ${token}` } : {},
    body: form,
  });

  if (response.status === 401) {
    handle401Unauthorized();
    throw new Error('Unauthorized');
  }

  if (!response.ok) throw new Error((await response.text()) || 'Request failed');
  clearAdminApiCache();
  return response.json() as Promise<T>;
}

export function resolveApiUrl(path: string): string {
  if (!path) return '';
  if (/^https?:\/\//i.test(path)) return path;
  const cleanPath = path.startsWith('/') ? path : `/${path}`;
  const base = API_URL.replace(/\/+$/, '');
  if (base.endsWith('/api') && cleanPath.startsWith('/api/')) {
    return `${base.replace(/\/api$/, '')}${cleanPath}`;
  }
  if (base.endsWith('/api')) {
    return `${base.replace(/\/api$/, '')}${cleanPath}`;
  }
  return `${base}${cleanPath}`;
}

export function apiMediaUrl(path?: string): string {
  if (!path) return '';
  return resolveApiUrl(path);
}

export async function fetchProtectedMediaBlobUrl(path: string): Promise<string> {
  const token = getValidToken();
  const url = resolveApiUrl(path);
  const response = await fetch(url, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });

  if (response.status === 401) {
    handle401Unauthorized();
    throw new Error('Unauthorized');
  }
  if (!response.ok) throw new Error('Unable to load the payment receipt.');

  const blob = await response.blob();
  return URL.createObjectURL(blob);
}

export async function openProtectedMedia(path: string): Promise<void> {
  const objectUrl = await fetchProtectedMediaBlobUrl(path);
  const receiptWindow = window.open(objectUrl, '_blank', 'noopener,noreferrer');
  if (!receiptWindow) {
    const a = document.createElement('a');
    a.href = objectUrl;
    a.target = '_blank';
    a.rel = 'noopener,noreferrer';
    document.body.appendChild(a);
    a.click();
    a.remove();
  }
  window.setTimeout(() => URL.revokeObjectURL(objectUrl), 120_000);
}

export interface ApiAuditLog {
  id: string;
  timestamp: string;
  adminEmail: string;
  adminRole: string;
  action: string;
  details: string;
  category: string;
}

export type ApiTournamentTeam = {
  id: string;
  tournamentId: string;
  teamName: string;
  captainName?: string;
  captainPhone?: string;
  amountDue: number;
  status: string;
  paymentStatus: string;
  paymentScreenshotUploaded: boolean;
  paymentScreenshotUrl?: string;
  qrToken?: string;
  trackingCode?: string;
  rejectionReason?: string;
  joinedAtUtc: string;
};

export type ApiFriendlyTournament = {
  id: string;
  courtId: string;
  courtName: string;
  courtPlace: string;
  courtPaymentPhone?: string;
  title: string;
  sportType: string;
  format: string;
  level: string;
  matchDays: string;
  date: string;
  fromHour: number;
  toHour: number;
  courtBookingPrice: number;
  teamShareAmount: number;
  activationFeeAmount: number;
  activationPaymentStatus: string;
  activationScreenshotUploaded: boolean;
  activationScreenshotUrl?: string;
  activationRejectionReason?: string;
  registeredTeamsCount: number;
  maxTeams: number;
  status: string;
  registrationDeadlineUtc: string;
  paymentDeadlineUtc: string;
  cancellationReason?: string;
  createdAtUtc: string;
};
