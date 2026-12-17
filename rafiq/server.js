// رفيق السفر — خادم بسيط بدون أي مكتبات خارجية
// يقدّم واجهة التطبيق، ويحفظ آخر حالة لكل رحلة، ويرسل التنبيهات للأهل.
const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = process.env.PORT || 8080;
const PUBLIC = path.join(__dirname, 'public');

// إعدادات اختيارية لإرسال SMS / واتساب تلقائياً عبر Twilio
const TWILIO_SID = process.env.TWILIO_ACCOUNT_SID || '';
const TWILIO_TOKEN = process.env.TWILIO_AUTH_TOKEN || '';
const TWILIO_FROM = process.env.TWILIO_FROM || ''; // رقم SMS أو whatsapp:+14155238886

// الرحلات محفوظة في الذاكرة: { id: { familyKey, name, last, history[], alerts[] } }
const trips = new Map();
const MAX_HISTORY = 500;

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json',
  '.svg': 'image/svg+xml',
};

function send(res, status, body) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(body));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let data = '';
    req.on('data', (c) => {
      data += c;
      if (data.length > 64 * 1024) { reject(new Error('too large')); req.destroy(); }
    });
    req.on('end', () => {
      try { resolve(data ? JSON.parse(data) : {}); } catch (e) { reject(e); }
    });
  });
}

function sendTwilio(to, text) {
  return new Promise((resolve) => {
    if (!TWILIO_SID || !TWILIO_TOKEN || !TWILIO_FROM) return resolve({ to, ok: false, reason: 'not-configured' });
    const whatsapp = TWILIO_FROM.startsWith('whatsapp:');
    const form = new URLSearchParams({
      From: TWILIO_FROM,
      To: whatsapp ? `whatsapp:${to}` : to,
      Body: text,
    }).toString();
    const req = https.request({
      hostname: 'api.twilio.com',
      path: `/2010-04-01/Accounts/${TWILIO_SID}/Messages.json`,
      method: 'POST',
      auth: `${TWILIO_SID}:${TWILIO_TOKEN}`,
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'Content-Length': Buffer.byteLength(form) },
    }, (r) => {
      r.resume();
      r.on('end', () => resolve({ to, ok: r.statusCode < 300, status: r.statusCode }));
    });
    req.on('error', (e) => resolve({ to, ok: false, reason: e.message }));
    req.end(form);
  });
}

function getTrip(id, key) {
  const t = trips.get(id);
  if (!t || t.ownerKey !== key) return null;
  return t;
}

async function api(req, res, url) {
  // إنشاء رحلة جديدة: يرجع رابط المتابعة للأهل
  if (req.method === 'POST' && url.pathname === '/api/trips') {
    const body = await readBody(req);
    const id = crypto.randomBytes(6).toString('hex');
    const trip = {
      id,
      ownerKey: crypto.randomBytes(16).toString('hex'),
      familyKey: crypto.randomBytes(8).toString('hex'),
      name: String(body.name || 'المسافر').slice(0, 60),
      last: null,
      history: [],
      alerts: [],
    };
    trips.set(id, trip);
    return send(res, 201, { id, ownerKey: trip.ownerKey, familyKey: trip.familyKey });
  }

  // المسافر يرسل حالته (الموقع + النبض) دورياً
  let m = url.pathname.match(/^\/api\/trips\/([a-f0-9]+)\/status$/);
  if (req.method === 'POST' && m) {
    const trip = getTrip(m[1], req.headers['x-owner-key']);
    if (!trip) return send(res, 404, { error: 'not found' });
    const b = await readBody(req);
    const status = {
      t: Date.now(),
      lat: Number(b.lat) || null,
      lng: Number(b.lng) || null,
      acc: Number(b.acc) || null,
      hr: Number(b.hr) || null,
      country: b.country ? String(b.country).slice(0, 40) : null,
      battery: b.battery != null ? Number(b.battery) : null,
      band: !!b.band,
    };
    trip.last = status;
    trip.history.push(status);
    if (trip.history.length > MAX_HISTORY) trip.history.shift();
    return send(res, 200, { ok: true });
  }

  // تنبيه طارئ: يُحفظ ويُرسل للأهل (إن كان Twilio مُعداً)
  m = url.pathname.match(/^\/api\/trips\/([a-f0-9]+)\/alert$/);
  if (req.method === 'POST' && m) {
    const trip = getTrip(m[1], req.headers['x-owner-key']);
    if (!trip) return send(res, 404, { error: 'not found' });
    const b = await readBody(req);
    const alert = { t: Date.now(), reason: String(b.reason || '').slice(0, 200), message: String(b.message || '').slice(0, 1000) };
    trip.alerts.push(alert);
    const phones = Array.isArray(b.phones) ? b.phones.slice(0, 10).map(String) : [];
    const results = await Promise.all(phones.map((p) => sendTwilio(p, alert.message)));
    const sent = results.some((r) => r.ok);
    return send(res, 200, { ok: true, sent, results });
  }

  // صفحة الأهل تقرأ حالة المسافر
  m = url.pathname.match(/^\/api\/trips\/([a-f0-9]+)$/);
  if (req.method === 'GET' && m) {
    const trip = trips.get(m[1]);
    if (!trip || trip.familyKey !== url.searchParams.get('k')) return send(res, 404, { error: 'not found' });
    return send(res, 200, {
      name: trip.name,
      last: trip.last,
      history: trip.history.slice(-60),
      alerts: trip.alerts.slice(-20),
    });
  }

  if (req.method === 'GET' && url.pathname === '/api/config') {
    return send(res, 200, { autoSend: !!(TWILIO_SID && TWILIO_TOKEN && TWILIO_FROM) });
  }

  send(res, 404, { error: 'not found' });
}

function serveStatic(req, res, url) {
  let p = decodeURIComponent(url.pathname);
  if (p === '/') p = '/index.html';
  if (p === '/family') p = '/family.html';
  const file = path.normalize(path.join(PUBLIC, p));
  if (!file.startsWith(PUBLIC)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, data) => {
    if (err) { res.writeHead(404); return res.end('Not found'); }
    res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream' });
    res.end(data);
  });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  try {
    if (url.pathname.startsWith('/api/')) return await api(req, res, url);
    serveStatic(req, res, url);
  } catch (e) {
    send(res, 400, { error: 'bad request' });
  }
});

if (require.main === module) {
  server.listen(PORT, () => {
    console.log(`رفيق السفر يعمل على http://localhost:${PORT}`);
    console.log(TWILIO_SID ? 'الإرسال التلقائي عبر Twilio: مفعّل' : 'الإرسال التلقائي عبر Twilio: غير مُعد (سيُستخدم واتساب/SMS من الجوال)');
  });
}

module.exports = { server, trips };
