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

export async function companyGet<T>(path: string): Promise<T> {
  const token = getToken();
  const res = await fetch(`${API_URL}${path}`, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });
  if (res.status === 401) {
    clearSession();
    window.location.reload();
  }
  if (!res.ok) throw new Error(await res.text());
  return res.json() as Promise<T>;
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
  return res.status === 204 ? (undefined as T) : (res.json() as Promise<T>);
}
