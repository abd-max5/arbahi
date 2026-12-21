// رفيق السفر — خادم المتابعة والتنبيهات (بدون أي مكتبات خارجية، Node 20+)
// يقدّم واجهة الويب، ويحفظ آخر حالة لكل رحلة في ملف، ويرسل التنبيهات للأهل عبر Twilio.
'use strict';
const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PUBLIC = path.join(__dirname, 'public');
const MAX_HISTORY = 500;
const MAX_ALERTS = 50;
const MAX_CONTACTS = 5;
const PHONE_RE = /^\+\d{8,15}$/;

function loadConfig(env = process.env) {
  return {
    port: Number(env.PORT) || 8080,
    dataFile: env.DATA_FILE || path.join(env.DATA_DIR || path.join(__dirname, 'data'), 'trips.json'),
    tripTtlDays: Number(env.TRIP_TTL_DAYS) || 30,
    // صفحة الأهل: افتراضياً على نفس الخادم
    familyPageUrl: env.FAMILY_PAGE_URL || '',
    trustProxy: env.TRUST_PROXY === '1' || env.TRUST_PROXY === 'true',
    twilio: {
      sid: env.TWILIO_ACCOUNT_SID || '',
      token: env.TWILIO_AUTH_TOKEN || '',
      from: env.TWILIO_FROM || '', // رقم SMS أو whatsapp:+14155238886
    },
    // أرقام الأهل المسموح الإرسال لها تلقائياً (يحمي حساب Twilio من سوء الاستخدام)
    allowedPrefixes: (env.ALLOWED_PREFIXES || '+966,+971,+974,+973,+965,+968')
      .split(',').map((s) => s.trim()).filter(Boolean),
  };
}

// ---------------------------------------------------------------------------
// التخزين: خريطة في الذاكرة تُحفظ في ملف JSON (كتابة ذرّية مؤجلة)
// ---------------------------------------------------------------------------
function createStore(file, log) {
  const trips = new Map();
  let timer = null;
  let writing = Promise.resolve();

  try {
    const raw = JSON.parse(fs.readFileSync(file, 'utf8'));
    for (const t of raw.trips || []) trips.set(t.id, t);
    log(`تم تحميل ${trips.size} رحلة من ${file}`);
  } catch (e) {
    if (e.code !== 'ENOENT') log(`تعذّر قراءة ملف البيانات: ${e.message}`);
  }

  function flush() {
    clearTimeout(timer);
    timer = null;
    const data = JSON.stringify({ v: 1, trips: [...trips.values()] });
    writing = writing.then(async () => {
      await fs.promises.mkdir(path.dirname(file), { recursive: true });
      const tmp = `${file}.${process.pid}.tmp`;
      await fs.promises.writeFile(tmp, data, { mode: 0o600 });
      await fs.promises.rename(tmp, file);
    }).catch((e) => log(`تعذّر حفظ البيانات: ${e.message}`));
    return writing;
  }

  return {
    trips,
    save() { if (!timer) timer = setTimeout(flush, 1000); },
    flush,
    prune(ttlMs, now = Date.now()) {
      let n = 0;
      for (const [id, t] of trips) {
        if (now - (t.updatedAt || t.createdAt) > ttlMs) { trips.delete(id); n++; }
      }
      if (n) this.save();
      return n;
    },
  };
}

// ---------------------------------------------------------------------------
// حدّ الطلبات: نافذة زمنية ثابتة لكل مفتاح
// ---------------------------------------------------------------------------
function createLimiter() {
  const hits = new Map();
  return {
    allow(key, max, windowMs, now = Date.now()) {
      let h = hits.get(key);
      if (!h || now >= h.reset) { h = { count: 0, reset: now + windowMs }; hits.set(key, h); }
      h.count++;
      return h.count <= max;
    },
    sweep(now = Date.now()) { for (const [k, h] of hits) if (now >= h.reset) hits.delete(k); },
  };
}

// ---------------------------------------------------------------------------
// Twilio
// ---------------------------------------------------------------------------
function sendTwilio(cfg, to, text) {
  return new Promise((resolve) => {
    const { sid, token, from } = cfg.twilio;
    if (!sid || !token || !from) return resolve({ to, ok: false, reason: 'not-configured' });
    if (!cfg.allowedPrefixes.some((p) => to.startsWith(p))) return resolve({ to, ok: false, reason: 'prefix-not-allowed' });
    const whatsapp = from.startsWith('whatsapp:');
    const form = new URLSearchParams({ From: from, To: whatsapp ? `whatsapp:${to}` : to, Body: text }).toString();
    const req = https.request({
      hostname: 'api.twilio.com',
      path: `/2010-04-01/Accounts/${encodeURIComponent(sid)}/Messages.json`,
      method: 'POST',
      auth: `${sid}:${token}`,
      timeout: 15000,
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'Content-Length': Buffer.byteLength(form) },
    }, (r) => {
      r.resume();
      r.on('end', () => resolve({ to, ok: r.statusCode < 300, status: r.statusCode }));
    });
    req.on('timeout', () => req.destroy(new Error('timeout')));
    req.on('error', (e) => resolve({ to, ok: false, reason: e.message }));
    req.end(form);
  });
}

// ---------------------------------------------------------------------------
// أدوات HTTP
// ---------------------------------------------------------------------------
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
};

const CSP = [
  "default-src 'self'",
  "script-src 'self'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data:",
  "connect-src 'self'",
  'frame-src https://www.openstreetmap.org',
  "frame-ancestors 'none'",
  "base-uri 'none'",
  "form-action 'none'",
].join('; ');

function securityHeaders(req, res, cfg) {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  // رابط الأهل يحتوي مفتاحاً سرياً: لا نرسله لأي موقع آخر
  res.setHeader('Referrer-Policy', 'no-referrer');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Permissions-Policy', 'geolocation=(self), bluetooth=(self), camera=(), microphone=()');
  res.setHeader('Content-Security-Policy', CSP);
  res.setHeader('Cross-Origin-Opener-Policy', 'same-origin');
  if (cfg.trustProxy && req.headers['x-forwarded-proto'] === 'https') {
    res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
  }
}

function send(res, status, body, extra = {}) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...extra });
  res.end(JSON.stringify(body));
}

class HttpError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

function readBody(req, limit = 16 * 1024) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > limit) {
        // نتجاهل بقية الطلب ونرد 413 بدل قطع الاتصال فجأة
        req.removeAllListeners('data');
        req.resume();
        reject(new HttpError(413, 'too large'));
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => {
      const data = Buffer.concat(chunks).toString('utf8');
      try { resolve(data ? JSON.parse(data) : {}); } catch { reject(new HttpError(400, 'invalid json')); }
    });
    req.on('error', reject);
  });
}

function clientIp(req, cfg) {
  if (cfg.trustProxy) {
    const xf = req.headers['x-forwarded-for'];
    if (xf) return String(xf).split(',')[0].trim();
  }
  return req.socket.remoteAddress || 'unknown';
}

function safeEqual(a, b) {
  const x = Buffer.from(String(a || ''));
  const y = Buffer.from(String(b || ''));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

const num = (v, min, max) => {
  const n = Number(v);
  return v == null || v === '' || !Number.isFinite(n) || n < min || n > max ? null : n;
};

// ---------------------------------------------------------------------------
// الخادم
// ---------------------------------------------------------------------------
function createApp(cfg = loadConfig(), log = console.log) {
  const store = createStore(cfg.dataFile, log);
  const limiter = createLimiter();
  const ttlMs = cfg.tripTtlDays * 24 * 3600 * 1000;
  const autoSend = !!(cfg.twilio.sid && cfg.twilio.token && cfg.twilio.from);

  const limit = (key, max, windowMs) => {
    if (!limiter.allow(key, max, windowMs)) throw new HttpError(429, 'too many requests');
  };

  function familyUrl(req, id, familyKey) {
    const proto = cfg.trustProxy && req.headers['x-forwarded-proto'] === 'https' ? 'https' : 'http';
    const page = cfg.familyPageUrl || `${proto}://${req.headers.host}/family`;
    const sep = page.includes('?') ? '&' : '?';
    return `${page}${sep}trip=${encodeURIComponent(id)}&k=${encodeURIComponent(familyKey)}`;
  }

  function ownedTrip(req, id) {
    const t = store.trips.get(id);
    if (!t || !safeEqual(t.ownerKey, req.headers['x-owner-key'])) throw new HttpError(404, 'not found');
    return t;
  }

  async function api(req, res, url, ip) {
    const p = url.pathname;

    if (req.method === 'GET' && p === '/api/config') {
      return send(res, 200, { autoSend, allowedPrefixes: cfg.allowedPrefixes });
    }

    // إنشاء رحلة: تُثبَّت أرقام الأهل هنا، والتنبيهات لا تُرسل إلا لها
    if (req.method === 'POST' && p === '/api/trips') {
      limit(`create:${ip}`, 20, 3600e3);
      const b = await readBody(req);
      const phones = [...new Set((Array.isArray(b.phones) ? b.phones : []).map(String))];
      if (phones.length > MAX_CONTACTS || phones.some((x) => !PHONE_RE.test(x))) {
        throw new HttpError(400, 'invalid phones');
      }
      const now = Date.now();
      const trip = {
        id: crypto.randomBytes(9).toString('base64url'),
        ownerKey: crypto.randomBytes(24).toString('base64url'),
        familyKey: crypto.randomBytes(12).toString('base64url'),
        name: String(b.name || 'المسافر').slice(0, 60),
        phones,
        createdAt: now,
        updatedAt: now,
        last: null,
        history: [],
        alerts: [],
      };
      store.trips.set(trip.id, trip);
      store.save();
      return send(res, 201, {
        id: trip.id, ownerKey: trip.ownerKey, familyKey: trip.familyKey, autoSend,
        familyUrl: familyUrl(req, trip.id, trip.familyKey),
      });
    }

    let m = p.match(/^\/api\/trips\/([\w-]{6,32})\/status$/);
    if (req.method === 'POST' && m) {
      const trip = ownedTrip(req, m[1]);
      limit(`status:${trip.id}`, 60, 300e3);
      const b = await readBody(req);
      const status = {
        t: Date.now(),
        lat: num(b.lat, -90, 90),
        lng: num(b.lng, -180, 180),
        acc: num(b.acc, 0, 100000),
        hr: num(b.hr, 1, 250),
        country: b.country ? String(b.country).slice(0, 40) : null,
        battery: num(b.battery, 0, 100),
        band: !!b.band,
      };
      trip.last = status;
      trip.updatedAt = status.t;
      trip.history.push(status);
      if (trip.history.length > MAX_HISTORY) trip.history.splice(0, trip.history.length - MAX_HISTORY);
      store.save();
      return send(res, 200, { ok: true });
    }

    m = p.match(/^\/api\/trips\/([\w-]{6,32})\/alert$/);
    if (req.method === 'POST' && m) {
      const trip = ownedTrip(req, m[1]);
      limit(`alert:${trip.id}`, 6, 3600e3);
      const b = await readBody(req);
      const alert = {
        t: Date.now(),
        reason: String(b.reason || '').slice(0, 200),
        message: String(b.message || '').slice(0, 1200),
      };
      trip.alerts.push(alert);
      if (trip.alerts.length > MAX_ALERTS) trip.alerts.shift();
      trip.updatedAt = alert.t;
      store.save();
      const results = await Promise.all(trip.phones.map((to) => sendTwilio(cfg, to, alert.message)));
      results.filter((r) => !r.ok && r.reason !== 'not-configured')
        .forEach((r) => log(`فشل إرسال تنبيه للرحلة ${trip.id}: ${r.status || r.reason}`));
      return send(res, 200, { ok: true, sent: results.some((r) => r.ok), results: results.map(({ ok, reason }) => ({ ok, reason })) });
    }

    // إنهاء الرحلة وحذف بياناتها
    m = p.match(/^\/api\/trips\/([\w-]{6,32})$/);
    if (req.method === 'DELETE' && m) {
      const trip = ownedTrip(req, m[1]);
      store.trips.delete(trip.id);
      store.save();
      return send(res, 200, { ok: true });
    }

    // صفحة الأهل
    if (req.method === 'GET' && m) {
      limit(`family:${ip}`, 240, 60e3);
      const trip = store.trips.get(m[1]);
      if (!trip || !safeEqual(trip.familyKey, url.searchParams.get('k'))) throw new HttpError(404, 'not found');
      return send(res, 200, {
        name: trip.name,
        last: trip.last,
        history: trip.history.slice(-60),
        alerts: trip.alerts.slice(-20).map(({ t, reason, message }) => ({ t, reason, message })),
      }, { 'X-Robots-Tag': 'noindex' });
    }

    throw new HttpError(404, 'not found');
  }

  function serveStatic(req, res, url) {
    if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405); return res.end(); }
    let p;
    try { p = decodeURIComponent(url.pathname); } catch { res.writeHead(400); return res.end(); }
    if (p === '/') p = '/index.html';
    if (p === '/family') p = '/family.html';
    const file = path.normalize(path.join(PUBLIC, p));
    if (!file.startsWith(PUBLIC + path.sep)) { res.writeHead(403); return res.end(); }
    fs.readFile(file, (err, data) => {
      if (err) { res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' }); return res.end('Not found'); }
      const ext = path.extname(file);
      res.writeHead(200, {
        'Content-Type': MIME[ext] || 'application/octet-stream',
        'Cache-Control': ext === '.html' || p === '/sw.js' ? 'no-cache' : 'public, max-age=3600',
        ...(p === '/family.html' ? { 'X-Robots-Tag': 'noindex' } : {}),
      });
      res.end(req.method === 'HEAD' ? undefined : data);
    });
  }

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://localhost');
    securityHeaders(req, res, cfg);
    if (url.pathname === '/healthz') return send(res, 200, { ok: true, trips: store.trips.size });
    try {
      if (url.pathname.startsWith('/api/')) return await api(req, res, url, clientIp(req, cfg));
      serveStatic(req, res, url);
    } catch (e) {
      const status = e instanceof HttpError ? e.status : 500;
      if (status === 500) log(`خطأ: ${e.stack || e.message}`);
      if (!res.headersSent) send(res, status, { error: status === 500 ? 'server error' : e.message }, status === 413 ? { Connection: 'close' } : {});
    }
  });
  server.requestTimeout = 30000;
  server.headersTimeout = 15000;

  const maintenance = setInterval(() => {
    const n = store.prune(ttlMs);
    if (n) log(`حُذفت ${n} رحلة منتهية`);
    limiter.sweep();
  }, 3600e3);
  maintenance.unref();
  store.prune(ttlMs);

  async function close() {
    clearInterval(maintenance);
    const closed = new Promise((r) => server.close(() => r()));
    server.closeIdleConnections();
    await closed;
    await store.flush();
  }

  return { server, store, close, autoSend };
}

if (require.main === module) {
  const cfg = loadConfig();
  const app = createApp(cfg);
  app.server.listen(cfg.port, () => {
    console.log(`رفيق السفر يعمل على المنفذ ${cfg.port}`);
    console.log(`ملف البيانات: ${cfg.dataFile}`);
    console.log(app.autoSend
      ? `الإرسال التلقائي عبر Twilio: مفعّل (${cfg.allowedPrefixes.join(' ')})`
      : 'الإرسال التلقائي عبر Twilio: غير مُعد (سيُستخدم واتساب/SMS من الجوال)');
  });
  let closing = false;
  for (const sig of ['SIGTERM', 'SIGINT']) {
    process.on(sig, async () => {
      if (closing) return;
      closing = true;
      console.log('إيقاف الخادم وحفظ البيانات…');
      await app.close();
      process.exit(0);
    });
  }
}

module.exports = { createApp, loadConfig, createLimiter };
