// يحفظ واجهة التطبيق ليفتح حتى بدون إنترنت (التنبيه عبر SMS يبقى ممكناً)
const CACHE = 'rafiq-v3';
// مسارات نسبية حتى يعمل من جذر الموقع أو من مجلد فرعي (GitHub Pages)
const SHELL = ['./', 'index.html', 'style.css', 'app.js', 'gulf.js', 'config.js', 'manifest.webmanifest', 'icon.svg'];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))));
  self.clients.claim();
});

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.pathname.includes('/api/') || url.origin !== location.origin) return;
  // الشبكة أولاً، ثم النسخة المحفوظة
  e.respondWith(
    fetch(e.request)
      .then((r) => { const copy = r.clone(); caches.open(CACHE).then((c) => c.put(e.request, copy)); return r; })
      .catch(() => caches.match(e.request))
  );
});
