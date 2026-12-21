// يختبر منطق دالة Supabase (handler.ts) بقاعدة بيانات وهمية في الذاكرة
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHandler, routePath, twilioSender, sha256 } from '../supabase/functions/rafiq/handler.ts';

function memoryStore() {
  const trips = new Map();
  const status = [];
  const alerts = [];
  const hits = new Map();
  return {
    trips,
    async createTrip(t) { trips.set(t.id, { ...t }); },
    async getTrip(id) { return trips.get(id) ?? null; },
    async addStatus(id, s) {
      if (!trips.has(id)) return false;
      status.push({ id, s }); trips.get(id).last = s; return true;
    },
    async addAlert(id, a) { if (!trips.has(id)) return false; alerts.push({ id, a }); return true; },
    async deleteTrip(id) { trips.delete(id); },
    async recent(id) {
      return {
        history: status.filter((x) => x.id === id).map((x) => x.s).slice(-60),
        alerts: alerts.filter((x) => x.id === id).map((x) => x.a).slice(-20),
      };
    },
    async hit(key, max) { const n = (hits.get(key) ?? 0) + 1; hits.set(key, n); return n <= max; },
  };
}

function setup(sent = []) {
  const store = memoryStore();
  const handler = createHandler(store, {
    familyPageUrl: 'https://example.github.io/arbahi/rafiq/family.html',
    allowedPrefixes: ['+966', '+971'],
    autoSend: true,
    sendSms: async (to, text) => { sent.push({ to, text }); return { ok: true }; },
  });
  const BASE = 'https://proj.supabase.co/functions/v1/rafiq';
  const call = async (method, path, { body, headers } = {}) => {
    const r = await handler(new Request(BASE + path, {
      method,
      headers: { 'content-type': 'application/json', 'x-forwarded-for': '1.2.3.4', ...headers },
      body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
    }));
    const text = await r.text();
    return { status: r.status, headers: r.headers, json: text ? JSON.parse(text) : null };
  };
  return { store, call, sent };
}

test('استخراج المسار بعد اسم الدالة', () => {
  assert.equal(routePath('/rafiq/api/trips'), '/api/trips');
  assert.equal(routePath('/functions/v1/rafiq/api/trips/abc/status'), '/api/trips/abc/status');
  assert.equal(routePath('/rafiq/healthz'), '/healthz');
});

test('CORS والفحص الصحي', async () => {
  const { call } = setup();
  const o = await call('OPTIONS', '/api/trips');
  assert.equal(o.status, 204);
  const h = await call('GET', '/healthz');
  assert.equal(h.status, 200);
  assert.equal(h.headers.get('access-control-allow-origin'), '*');
});

test('دورة رحلة كاملة مع رابط الأهل والتنبيه', async () => {
  const sent = [];
  const { call, store } = setup(sent);
  const c = await call('POST', '/api/trips', { body: { name: 'عبدالله', phones: ['+966512345678', '+201001234567'] } });
  assert.equal(c.status, 201);
  const { id, ownerKey, familyKey, familyUrl } = c.json;
  assert.equal(familyUrl, `https://example.github.io/arbahi/rafiq/family.html?trip=${id}&k=${familyKey}`);
  // المفاتيح تُخزن مُجزّأة فقط
  assert.equal(store.trips.get(id).ownerKeyHash, await sha256(ownerKey));
  assert.equal(JSON.stringify(store.trips.get(id)).includes(ownerKey), false);

  const owner = { 'x-owner-key': ownerKey };
  assert.equal((await call('POST', `/api/trips/${id}/status`, { body: { hr: 80 } })).status, 404);
  assert.equal((await call('POST', `/api/trips/${id}/status`, { headers: { 'x-owner-key': 'wrong' }, body: { hr: 80 } })).status, 404);
  assert.equal((await call('POST', `/api/trips/${id}/status`, { headers: owner, body: { lat: 24.7, lng: 46.6, hr: 88, band: true } })).status, 200);

  const a = await call('POST', `/api/trips/${id}/alert`, { headers: owner, body: { reason: 'SOS', message: 'تنبيه', phones: ['+966599999999'] } });
  assert.equal(a.status, 200);
  assert.equal(a.json.sent, true);
  assert.deepEqual(sent.map((s) => s.to), ['+966512345678']); // رقم مصر خارج الرموز المسموحة، وأرقام الطلب تُتجاهل
  assert.equal(a.json.results[1].reason, 'prefix-not-allowed');

  const f = await call('GET', `/api/trips/${id}?k=${familyKey}`);
  assert.equal(f.status, 200);
  assert.equal(f.json.name, 'عبدالله');
  assert.equal(f.json.last.hr, 88);
  assert.equal(f.json.alerts[0].reason, 'SOS');
  assert.equal(JSON.stringify(f.json).includes('+966'), false);
  assert.equal((await call('GET', `/api/trips/${id}?k=nope`)).status, 404);
  assert.equal((await call('GET', `/api/trips/${id}`)).status, 404);

  assert.equal((await call('DELETE', `/api/trips/${id}`)).status, 404);
  assert.equal((await call('DELETE', `/api/trips/${id}`, { headers: owner })).status, 200);
  assert.equal((await call('GET', `/api/trips/${id}?k=${familyKey}`)).status, 404);
});

test('رفض المدخلات غير الصالحة وحدود الطلبات', async () => {
  const { call } = setup();
  assert.equal((await call('POST', '/api/trips', { body: { phones: ['0512345678'] } })).status, 400);
  assert.equal((await call('POST', '/api/trips', { body: '{bad' })).status, 400);
  assert.equal((await call('POST', '/api/trips', { body: { name: 'x'.repeat(20000) } })).status, 413);
  assert.equal((await call('GET', '/api/trips/..%2F..')).status, 404);
  assert.equal((await call('GET', '/api/unknown')).status, 404);

  const { json } = await call('POST', '/api/trips', { body: { phones: [] } });
  const owner = { 'x-owner-key': json.ownerKey };
  const codes = [];
  for (let i = 0; i < 7; i++) codes.push((await call('POST', `/api/trips/${json.id}/alert`, { headers: owner, body: { reason: 'x', message: 'y' } })).status);
  assert.deepEqual(codes, [200, 200, 200, 200, 200, 200, 429]);
});

test('مرسل Twilio', async () => {
  assert.deepEqual(await twilioSender('', '', '')('+966500000000', 'x'), { ok: false, reason: 'not-configured' });
  let req;
  const fake = async (url, init) => { req = { url, init }; return new Response('{}', { status: 201 }); };
  const r = await twilioSender('AC1', 'tok', 'whatsapp:+14155238886', fake)('+966500000000', 'مرحبا');
  assert.equal(r.ok, true);
  assert.match(req.url, /Accounts\/AC1\/Messages\.json$/);
  assert.equal(new URLSearchParams(req.init.body).get('To'), 'whatsapp:+966500000000');
  assert.equal(req.init.headers.Authorization, 'Basic ' + btoa('AC1:tok'));
});

test('رحلة حُذفت أثناء وصول تحديث ترجع 404 وليس خطأ خادم', async () => {
  const { call, store } = setup();
  const c = await call('POST', '/api/trips', { body: { name: 'سباق', phones: ['+966512345678'] } });
  const owner = { 'x-owner-key': c.json.ownerKey };
  // نحاكي إنهاء الرحلة مباشرة بعد التحقق منها وقبل الحفظ
  const getTrip = store.getTrip;
  store.getTrip = async (id) => { const t = await getTrip(id); store.trips.delete(id); return t; };
  const s = await call('POST', `/api/trips/${c.json.id}/status`, { headers: owner, body: { lat: 21.4, lng: 39.8 } });
  assert.equal(s.status, 404);

  const c2 = await call('POST', '/api/trips', { body: { name: 'سباق ٢', phones: ['+966512345678'] } });
  const a = await call('POST', `/api/trips/${c2.json.id}/alert`, {
    headers: { 'x-owner-key': c2.json.ownerKey }, body: { reason: 'x', message: 'y' },
  });
  assert.equal(a.status, 404);
});
