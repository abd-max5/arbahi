// تشغيل: npm test
'use strict';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { createApp, loadConfig, createLimiter } = require('../server.js');

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'rafiq-test-'));
const cfg = { ...loadConfig({}), dataFile: path.join(dir, 'trips.json') };
let app, base;
const quiet = () => {};

async function req(method, p, { body, headers } = {}) {
  const r = await fetch(base + p, {
    method,
    headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
  const text = await r.text();
  let json = null;
  try { json = JSON.parse(text); } catch { /* ليس JSON */ }
  return { status: r.status, json, text, headers: r.headers };
}

before(async () => {
  app = createApp(cfg, quiet);
  await new Promise((r) => app.server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${app.server.address().port}`;
});

after(async () => {
  await app.close();
  fs.rmSync(dir, { recursive: true, force: true });
});

test('الصفحات والفحص الصحي ورؤوس الأمان', async () => {
  const h = await req('GET', '/healthz');
  assert.equal(h.status, 200);
  const page = await req('GET', '/');
  assert.equal(page.status, 200);
  assert.match(page.text, /رفيق السفر/);
  assert.equal(page.headers.get('referrer-policy'), 'no-referrer');
  assert.match(page.headers.get('content-security-policy'), /default-src 'self'/);
  assert.equal((await req('GET', '/family')).status, 200);
  assert.equal((await req('GET', '/family.js')).status, 200);
  assert.equal((await req('GET', '/../server.js')).status, 404);
  const trav = await req('GET', '/%2e%2e/server.js');
  assert.notEqual(trav.status, 200);
  assert.equal(trav.text.includes('createServer'), false);
});

test('دورة رحلة كاملة: إنشاء، تحديث، تنبيه، متابعة الأهل، حذف', async () => {
  const c = await req('POST', '/api/trips', { body: { name: 'عبدالله', phones: ['+966512345678'] } });
  assert.equal(c.status, 201);
  const { id, ownerKey, familyKey } = c.json;
  assert.equal(c.json.familyUrl, `${base}/family?trip=${id}&k=${familyKey}`);
  const owner = { 'X-Owner-Key': ownerKey };

  // بدون مفتاح المالك: مرفوض
  assert.equal((await req('POST', `/api/trips/${id}/status`, { body: { hr: 80 } })).status, 404);

  const s = await req('POST', `/api/trips/${id}/status`, { headers: owner, body: { lat: 24.7, lng: 46.6, hr: 88, battery: 70, band: true, country: 'السعودية' } });
  assert.equal(s.status, 200);
  // قيم غير منطقية تُتجاهل
  await req('POST', `/api/trips/${id}/status`, { headers: owner, body: { lat: 999, lng: 46.6, hr: 9999 } });

  const a = await req('POST', `/api/trips/${id}/alert`, { headers: owner, body: { reason: 'SOS', message: 'تنبيه تجريبي', phones: ['+15550001111'] } });
  assert.equal(a.status, 200);
  assert.equal(a.json.sent, false); // Twilio غير مُعد في الاختبار
  assert.equal(a.json.results.length, 1); // يُرسل لأرقام الرحلة فقط وليس لأرقام الطلب

  assert.equal((await req('GET', `/api/trips/${id}?k=wrong`)).status, 404);
  const f = await req('GET', `/api/trips/${id}?k=${familyKey}`);
  assert.equal(f.status, 200);
  assert.equal(f.json.name, 'عبدالله');
  assert.equal(f.json.last.lat, null);
  assert.equal(f.json.last.hr, null);
  assert.equal(f.json.history[0].hr, 88);
  assert.equal(f.json.alerts[0].reason, 'SOS');
  assert.equal(f.json.ownerKey, undefined);
  assert.equal(JSON.stringify(f.json).includes('+966'), false); // أرقام الأهل لا تظهر

  assert.equal((await req('DELETE', `/api/trips/${id}`)).status, 404);
  assert.equal((await req('DELETE', `/api/trips/${id}`, { headers: owner })).status, 200);
  assert.equal((await req('GET', `/api/trips/${id}?k=${familyKey}`)).status, 404);
});

test('رفض المدخلات غير الصالحة', async () => {
  assert.equal((await req('POST', '/api/trips', { body: { phones: ['0512345678'] } })).status, 400);
  assert.equal((await req('POST', '/api/trips', { body: { phones: Array(6).fill(0).map((_, i) => `+96650000000${i}`) } })).status, 400);
  assert.equal((await req('POST', '/api/trips', { body: '{bad json' })).status, 400);
  assert.equal((await req('POST', '/api/trips', { body: { name: 'x'.repeat(20000) } })).status, 413);
  assert.equal((await req('GET', '/api/nothing')).status, 404);
});

test('حدّ التنبيهات لكل رحلة', async () => {
  const { json } = await req('POST', '/api/trips', { body: { phones: [] } });
  const owner = { 'X-Owner-Key': json.ownerKey };
  const codes = [];
  for (let i = 0; i < 7; i++) codes.push((await req('POST', `/api/trips/${json.id}/alert`, { headers: owner, body: { reason: 'x', message: 'y' } })).status);
  assert.deepEqual(codes, [200, 200, 200, 200, 200, 200, 429]);
});

test('البيانات تُحفظ في الملف وتُستعاد بعد إعادة التشغيل', async () => {
  const { json } = await req('POST', '/api/trips', { body: { name: 'محفوظ', phones: [] } });
  await app.store.flush();
  const saved = JSON.parse(fs.readFileSync(cfg.dataFile, 'utf8'));
  assert.ok(saved.trips.some((t) => t.id === json.id));
  const app2 = createApp(cfg, quiet);
  assert.equal(app2.store.trips.get(json.id).name, 'محفوظ');
  await app2.close();
});

test('حذف الرحلات المنتهية', () => {
  const t = { id: 'old', createdAt: 0, updatedAt: 0 };
  app.store.trips.set('old', t);
  assert.equal(app.store.prune(1000, 5000) >= 1, true);
  assert.equal(app.store.trips.has('old'), false);
});

test('محدِّد الطلبات', () => {
  const l = createLimiter();
  assert.equal(l.allow('k', 2, 1000, 0), true);
  assert.equal(l.allow('k', 2, 1000, 1), true);
  assert.equal(l.allow('k', 2, 1000, 2), false);
  assert.equal(l.allow('k', 2, 1000, 1001), true);
});
