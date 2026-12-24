const API_URL = import.meta.env.VITE_API_URL || 'http://localhost:5000/api';

export function getToken(): string | null {
  return localStorage.getItem('ym-company-token');
}

export function getRole(): string {
  return localStorage.getItem('ym-company-role') || '';
}

export function clearSession(): void {
  localStorage.removeItem('ym-company-token');
  localStorage.removeItem('ym-company-email');
  localStorage.removeItem('ym-company-role');
  clearCompanyApiCache();
}

export async function companyLogin(email: string, password: string) {
  const res = await fetch(`${API_URL}/auth/admin/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: email.trim(), password }),
  });

  if (!res.ok) {
    const data = await res.json().catch(() => ({}));
    throw new Error(data.message || 'Invalid email or password');
  }

  const data = await res.json();
  const role = data.role || data.Role || '';
  if (role !== 'SuperAdmin' && role !== 'Staff') {
    throw new Error('Access restricted to Yalla Match Company Staff and SuperAdmin.');
  }

  localStorage.setItem('ym-company-token', data.token);
  localStorage.setItem('ym-company-email', data.email);
  localStorage.setItem('ym-company-role', role);
  return { token: data.token as string, email: data.email as string, role: role as string };
}

const getCache = new Map<string, { data: unknown; expiresAt: number }>();
const inFlightGets = new Map<string, Promise<unknown>>();
const CACHE_TTL_MS = 30_000;

export function clearCompanyApiCache(prefix?: string): void {
  if (!prefix) {
    getCache.clear();
    return;
  }
  for (const key of getCache.keys()) {
    if (key.startsWith(prefix)) getCache.delete(key);
  }
}

export async function companyGet<T>(path: string, options?: { fresh?: boolean }): Promise<T> {
  const token = getToken() || '';
  const cacheKey = `${token}:${path}`;
  const now = Date.now();

  if (!options?.fresh) {
    const cached = getCache.get(cacheKey);
    if (cached && cached.expiresAt > now) {
      return cached.data as T;
    }
    const pending = inFlightGets.get(cacheKey);
    if (pending) {
      return pending as Promise<T>;
    }
  }

  const req = (async () => {
    const res = await fetch(`${API_URL}${path}`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    });
    if (res.status === 401) {
      clearSession();
      window.location.reload();
    }
    if (!res.ok) throw new Error(await res.text());
    const data = (await res.json()) as T;
    getCache.set(cacheKey, { data, expiresAt: Date.now() + CACHE_TTL_MS });
    return data;
  })().finally(() => {
    inFlightGets.delete(cacheKey);
  });

  inFlightGets.set(cacheKey, req);
  return req;
}

export async function companySend<T>(path: string, method: 'POST' | 'PUT' | 'DELETE', body?: unknown): Promise<T> {
  const token = getToken();
  const res = await fetch(`${API_URL}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (res.status === 401) {
    clearSession();
    window.location.reload();
  }
  if (!res.ok) throw new Error(await res.text());
  clearCompanyApiCache();
  return res.status === 204 ? (undefined as T) : (res.json() as Promise<T>);
}
