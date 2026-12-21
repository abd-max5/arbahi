// رفيق السفر — دالة Supabase: تربط المنطق في handler.ts بقاعدة البيانات
import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  createHandler, DEFAULT_PREFIXES, parsePrefixes, twilioSender,
  type Alert, type Status, type Store, type TripRow,
} from './handler.ts';

const env = (k: string, d = '') => Deno.env.get(k) ?? d;

function secretKey(): string {
  try {
    const keys = JSON.parse(env('SUPABASE_SECRET_KEYS', '{}'));
    if (keys.default) return keys.default;
  } catch { /* نرجع للمفتاح القديم */ }
  return env('SUPABASE_SERVICE_ROLE_KEY');
}

const db = createClient(env('SUPABASE_URL'), secretKey(), { auth: { persistSession: false } });

function check<T>(res: { data: T; error: { message: string } | null }): T {
  if (res.error) throw new Error(res.error.message);
  return res.data;
}

// 23503 = الرحلة حُذفت (انتهت) بين التحقق منها والحفظ
const tripGone = (res: { error: { code?: string; message: string } | null }) => {
  if (res.error?.code === '23503') return true;
  check(res);
  return false;
};

const toStatus = (row: { data: Status }) => row.data;
const toAlert = (row: { at: string; reason: string; message: string }): Alert => ({
  t: new Date(row.at).getTime(), reason: row.reason, message: row.message,
});

const store: Store = {
  async createTrip(t: TripRow) {
    check(await db.from('rafiq_trips').insert({
      id: t.id, owner_key_hash: t.ownerKeyHash, family_key_hash: t.familyKeyHash, name: t.name, phones: t.phones,
    }));
  },
  async getTrip(id) {
    const row = check(await db.from('rafiq_trips')
      .select('id, owner_key_hash, family_key_hash, name, phones, last').eq('id', id).maybeSingle());
    return row ? {
      id: row.id, ownerKeyHash: row.owner_key_hash, familyKeyHash: row.family_key_hash,
      name: row.name, phones: row.phones ?? [], last: row.last,
    } : null;
  },
  async addStatus(id, s) {
    const at = new Date(s.t).toISOString();
    if (tripGone(await db.from('rafiq_status').insert({ trip_id: id, at, data: s }))) return false;
    check(await db.from('rafiq_trips').update({ last: s, updated_at: at }).eq('id', id));
    return true;
  },
  async addAlert(id, a) {
    const at = new Date(a.t).toISOString();
    if (tripGone(await db.from('rafiq_alerts').insert({ trip_id: id, at, reason: a.reason, message: a.message }))) return false;
    check(await db.from('rafiq_trips').update({ updated_at: at }).eq('id', id));
    return true;
  },
  async deleteTrip(id) {
    check(await db.from('rafiq_trips').delete().eq('id', id));
  },
  async recent(id) {
    const [h, a] = await Promise.all([
      db.from('rafiq_status').select('data').eq('trip_id', id).order('at', { ascending: false }).limit(60),
      db.from('rafiq_alerts').select('at, reason, message').eq('trip_id', id).order('at', { ascending: false }).limit(20),
    ]);
    return {
      history: (check(h) ?? []).map(toStatus).reverse(),
      alerts: (check(a) ?? []).map(toAlert).reverse(),
    };
  },
  async hit(key, max, windowSeconds) {
    return check(await db.rpc('rafiq_hit', { p_key: key, p_max: max, p_window_seconds: windowSeconds })) === true;
  },
};

const sid = env('TWILIO_ACCOUNT_SID');
const token = env('TWILIO_AUTH_TOKEN');
const from = env('TWILIO_FROM');

const handler = createHandler(store, {
  familyPageUrl: env('FAMILY_PAGE_URL', 'https://abd-max5.github.io/arbahi/rafiq/family.html'),
  allowedPrefixes: parsePrefixes(env('ALLOWED_PREFIXES', DEFAULT_PREFIXES)),
  autoSend: !!(sid && token && from),
  sendSms: twilioSender(sid, token, from),
  log: (m) => console.error(m),
});

Deno.serve(handler);
