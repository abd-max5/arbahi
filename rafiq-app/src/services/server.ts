// الاتصال بخادم رفيق السفر (نفس الخادم الموجود في مجلد rafiq/)
import type { Trip } from './storage.ts';

const TIMEOUT_MS = 10000;

function clean(url: string) {
  return url.trim().replace(/\/+$/, '');
}

async function post<T>(base: string, path: string, body: unknown, ownerKey?: string): Promise<T> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const r = await fetch(clean(base) + path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Owner-Key': ownerKey ?? '' },
      body: JSON.stringify(body),
      signal: ctrl.signal,
    });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    return (await r.json()) as T;
  } finally {
    clearTimeout(timer);
  }
}

export async function createTrip(serverUrl: string, name: string) {
  return post<{ id: string; ownerKey: string; familyKey: string }>(serverUrl, '/api/trips', { name });
}

export type StatusPayload = {
  lat?: number; lng?: number; acc?: number | null;
  hr: number | null; country?: string | null; battery: number | null; band: boolean;
};

export async function pushStatus(trip: Trip, status: StatusPayload) {
  if (!trip.id || !trip.serverUrl) return;
  await post(trip.serverUrl, `/api/trips/${trip.id}/status`, status, trip.ownerKey);
}

export async function sendServerAlert(trip: Trip, reason: string, message: string, phones: string[]) {
  if (!trip.id || !trip.serverUrl) return { sent: false };
  return post<{ ok: boolean; sent: boolean }>(trip.serverUrl, `/api/trips/${trip.id}/alert`, { reason, message, phones }, trip.ownerKey);
}

export function familyLink(trip: Trip | null): string | null {
  if (!trip?.id || !trip.serverUrl) return null;
  return `${clean(trip.serverUrl)}/family?trip=${trip.id}&k=${trip.familyKey}`;
}
