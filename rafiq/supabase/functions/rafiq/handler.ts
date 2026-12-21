// رفيق السفر — منطق الخادم لدالة Supabase (يعمل في Deno، ويُختبر في Node)
// نفس واجهة server.js: /api/trips و/status و/alert وصفحة الأهل.

export type Status = {
  t: number; lat: number | null; lng: number | null; acc: number | null; hr: number | null;
  country: string | null; battery: number | null; band: boolean;
};
export type Alert = { t: number; reason: string; message: string };
export type TripRow = {
  id: string; ownerKeyHash: string; familyKeyHash: string; name: string; phones: string[];
  last: Status | null;
};

export interface Store {
  createTrip(t: TripRow): Promise<void>;
  getTrip(id: string): Promise<TripRow | null>;
  /** يرجع false إذا حُذفت الرحلة أثناء الطلب */
  addStatus(id: string, s: Status): Promise<boolean>;
  addAlert(id: string, a: Alert): Promise<boolean>;
  deleteTrip(id: string): Promise<void>;
  recent(id: string): Promise<{ history: Status[]; alerts: Alert[] }>;
  /** true إذا الطلب ضمن الحد */
  hit(key: string, max: number, windowSeconds: number): Promise<boolean>;
}

export type SmsResult = { ok: boolean; reason?: string };
export type Config = {
  familyPageUrl: string;
  allowedPrefixes: string[];
  autoSend: boolean;
  sendSms: (to: string, text: string) => Promise<SmsResult>;
  log?: (msg: string) => void;
};

const PHONE_RE = /^\+\d{8,15}$/;
const ID_RE = /^[\w-]{6,32}$/;
const MAX_CONTACTS = 5;
const MAX_BODY = 16 * 1024;

export const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, x-owner-key, authorization, apikey, x-client-info',
  'Access-Control-Max-Age': '86400',
};

class HttpError extends Error {
  status: number;
  constructor(status: number, message: string) { super(message); this.status = status; }
}

function json(status: number, body: unknown, extra: Record<string, string> = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS,
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      'Referrer-Policy': 'no-referrer',
      'X-Content-Type-Options': 'nosniff',
      ...extra,
    },
  });
}

function b64url(bytes: Uint8Array): string {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function randomToken(n: number): string {
  return b64url(crypto.getRandomValues(new Uint8Array(n)));
}

export async function sha256(text: string): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));
  return [...d].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function sameHash(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function readJson(req: Request): Promise<Record<string, unknown>> {
  const text = await req.text();
  if (text.length > MAX_BODY) throw new HttpError(413, 'too large');
  if (!text) return {};
  try {
    const v = JSON.parse(text);
    return v && typeof v === 'object' ? v : {};
  } catch {
    throw new HttpError(400, 'invalid json');
  }
}

const num = (v: unknown, min: number, max: number): number | null => {
  const n = Number(v);
  return v == null || v === '' || !Number.isFinite(n) || n < min || n > max ? null : n;
};

function clientIp(req: Request): string {
  const xf = req.headers.get('x-forwarded-for');
  return xf ? xf.split(',')[0].trim() : 'unknown';
}

/** يستخرج المسار بعد اسم الدالة: /functions/v1/rafiq/api/trips → /api/trips */
export function routePath(pathname: string): string {
  const i = pathname.indexOf('/api/');
  if (i >= 0) return pathname.slice(i);
  return pathname.endsWith('/healthz') ? '/healthz' : pathname;
}

export function familyUrl(cfg: Config, id: string, familyKey: string): string {
  const sep = cfg.familyPageUrl.includes('?') ? '&' : '?';
  return `${cfg.familyPageUrl}${sep}trip=${encodeURIComponent(id)}&k=${encodeURIComponent(familyKey)}`;
}

export function createHandler(store: Store, cfg: Config) {
  const log = cfg.log ?? (() => {});

  const limit = async (key: string, max: number, windowSeconds: number) => {
    if (!(await store.hit(key, max, windowSeconds))) throw new HttpError(429, 'too many requests');
  };

  async function ownedTrip(req: Request, id: string): Promise<TripRow> {
    const key = req.headers.get('x-owner-key') ?? '';
    const trip = ID_RE.test(id) ? await store.getTrip(id) : null;
    if (!trip || !key || !sameHash(trip.ownerKeyHash, await sha256(key))) throw new HttpError(404, 'not found');
    return trip;
  }

  async function route(req: Request): Promise<Response> {
    const url = new URL(req.url);
    const p = routePath(url.pathname);
    const ip = clientIp(req);

    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    if (req.method === 'GET' && p === '/healthz') return json(200, { ok: true });
    if (req.method === 'GET' && p === '/api/config') {
      return json(200, { autoSend: cfg.autoSend, allowedPrefixes: cfg.allowedPrefixes });
    }

    if (req.method === 'POST' && p === '/api/trips') {
      await limit(`create:${ip}`, 20, 3600);
      const b = await readJson(req);
      const phones = [...new Set((Array.isArray(b.phones) ? b.phones : []).map(String))];
      if (phones.length > MAX_CONTACTS || phones.some((x) => !PHONE_RE.test(x))) throw new HttpError(400, 'invalid phones');
      const id = randomToken(9);
      const ownerKey = randomToken(24);
      const familyKey = randomToken(12);
      await store.createTrip({
        id,
        ownerKeyHash: await sha256(ownerKey),
        familyKeyHash: await sha256(familyKey),
        name: String(b.name || 'المسافر').slice(0, 60),
        phones,
        last: null,
      });
      return json(201, { id, ownerKey, familyKey, familyUrl: familyUrl(cfg, id, familyKey), autoSend: cfg.autoSend });
    }

    let m = p.match(/^\/api\/trips\/([^/]+)\/status$/);
    if (req.method === 'POST' && m) {
      const trip = await ownedTrip(req, m[1]);
      await limit(`status:${trip.id}`, 60, 300);
      const b = await readJson(req);
      const saved = await store.addStatus(trip.id, {
        t: Date.now(),
        lat: num(b.lat, -90, 90),
        lng: num(b.lng, -180, 180),
        acc: num(b.acc, 0, 100000),
        hr: num(b.hr, 1, 250),
        country: b.country ? String(b.country).slice(0, 40) : null,
        battery: num(b.battery, 0, 100),
        band: !!b.band,
      });
      if (!saved) throw new HttpError(404, 'not found');
      return json(200, { ok: true });
    }

    m = p.match(/^\/api\/trips\/([^/]+)\/alert$/);
    if (req.method === 'POST' && m) {
      const trip = await ownedTrip(req, m[1]);
      await limit(`alert:${trip.id}`, 6, 3600);
      const b = await readJson(req);
      const alert = { t: Date.now(), reason: String(b.reason || '').slice(0, 200), message: String(b.message || '').slice(0, 1200) };
      if (!(await store.addAlert(trip.id, alert))) throw new HttpError(404, 'not found');
      // لا نرسل إلا لأرقام الرحلة المسجلة (وليس لأرقام في الطلب)
      const results = await Promise.all(trip.phones.map(async (to) => {
        if (!cfg.allowedPrefixes.some((pre) => to.startsWith(pre))) return { ok: false, reason: 'prefix-not-allowed' };
        try { return await cfg.sendSms(to, alert.message); } catch (e) { return { ok: false, reason: String(e) }; }
      }));
      results.filter((r) => !r.ok && r.reason !== 'not-configured').forEach((r) => log(`alert send failed: ${r.reason}`));
      return json(200, { ok: true, sent: results.some((r) => r.ok), results });
    }

    m = p.match(/^\/api\/trips\/([^/]+)$/);
    if (req.method === 'DELETE' && m) {
      const trip = await ownedTrip(req, m[1]);
      await store.deleteTrip(trip.id);
      return json(200, { ok: true });
    }

    if (req.method === 'GET' && m) {
      await limit(`family:${ip}`, 240, 60);
      const trip = ID_RE.test(m[1]) ? await store.getTrip(m[1]) : null;
      const k = url.searchParams.get('k') ?? '';
      if (!trip || !k || !sameHash(trip.familyKeyHash, await sha256(k))) throw new HttpError(404, 'not found');
      const { history, alerts } = await store.recent(trip.id);
      return json(200, { name: trip.name, last: trip.last, history, alerts }, { 'X-Robots-Tag': 'noindex' });
    }

    throw new HttpError(404, 'not found');
  }

  return async (req: Request): Promise<Response> => {
    try {
      return await route(req);
    } catch (e) {
      if (e instanceof HttpError) return json(e.status, { error: e.message });
      log(`error: ${(e as Error)?.stack ?? e}`);
      return json(500, { error: 'server error' });
    }
  };
}

/** إرسال SMS/واتساب عبر Twilio (اختياري) */
export function twilioSender(sid: string, token: string, from: string, fetchFn: typeof fetch = fetch) {
  return async (to: string, text: string): Promise<SmsResult> => {
    if (!sid || !token || !from) return { ok: false, reason: 'not-configured' };
    const whatsapp = from.startsWith('whatsapp:');
    const r = await fetchFn(`https://api.twilio.com/2010-04-01/Accounts/${encodeURIComponent(sid)}/Messages.json`, {
      method: 'POST',
      headers: {
        Authorization: 'Basic ' + btoa(`${sid}:${token}`),
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams({ From: from, To: whatsapp ? `whatsapp:${to}` : to, Body: text }).toString(),
    });
    await r.body?.cancel();
    return r.ok ? { ok: true } : { ok: false, reason: `twilio ${r.status}` };
  };
}

export const DEFAULT_PREFIXES = '+966,+971,+974,+973,+965,+968';
export const parsePrefixes = (s: string) => s.split(',').map((x) => x.trim()).filter(Boolean);
