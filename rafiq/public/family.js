// صفحة متابعة الأهل
const $ = (id) => document.getElementById(id);
const API_BASE = (window.RAFIQ_API_BASE || '').replace(/\/+$/, '');
const q = new URLSearchParams(location.search);
const trip = q.get('trip'), key = q.get('k');
let lastAlertSeen = 0, lastMapKey = '';

function ago(t) {
  const s = Math.round((Date.now() - t) / 1000);
  if (s < 60) return `قبل ${s} ثانية`;
  if (s < 3600) return `قبل ${Math.round(s / 60)} دقيقة`;
  return `قبل ${Math.round(s / 3600)} ساعة`;
}

function drawChart(history) {
  const pts = history.filter((h) => h.hr).map((h) => h.hr);
  const svg = $('chart');
  if (pts.length < 2) { svg.innerHTML = '<text x="150" y="45" text-anchor="middle" font-size="10" fill="#888">لا توجد قراءات كافية</text>'; return; }
  const min = Math.min(...pts, 50) - 5, max = Math.max(...pts, 110) + 5;
  const d = pts.map((v, i) => `${(i / (pts.length - 1)) * 300},${80 - ((v - min) / (max - min)) * 80}`).join(' ');
  svg.innerHTML = `<polyline points="${d}" fill="none" stroke="#c0392b" stroke-width="2" vector-effect="non-scaling-stroke"/>`;
}

async function refresh() {
  try {
    const r = await fetch(`${API_BASE}/api/trips/${encodeURIComponent(trip)}?k=${encodeURIComponent(key)}`, { cache: 'no-store' });
    if (!r.ok) { $('who').textContent = '— الرابط غير صحيح أو انتهت الرحلة'; return; }
    const data = await r.json();
    $('who').textContent = data.name;
    const s = data.last;
    if (!s) { $('fresh').textContent = 'بانتظار أول تحديث'; return; }

    const stale = Date.now() - s.t > 3 * 60 * 1000;
    $('fresh').textContent = 'آخر تحديث ' + ago(s.t);
    $('fresh').className = 'pill' + (stale ? ' bad' : '');
    $('hr').textContent = s.hr || '--';
    $('band').textContent = s.band ? 'السوارة متصلة' : 'السوارة غير متصلة';
    $('battery').textContent = s.battery != null ? `🔋 بطارية الجوال ${s.battery}%` : '';

    if (s.lat && s.lng) {
      const c = detectGulfCountry(s.lat, s.lng);
      $('flag').textContent = c ? c.flag : '🌍';
      $('country').textContent = c ? c.name : (s.country || 'خارج الخليج');
      const mk = `${s.lat.toFixed(4)},${s.lng.toFixed(4)}`;
      if (mk !== lastMapKey) {
        lastMapKey = mk;
        const dd = 0.01;
        $('map').src = `https://www.openstreetmap.org/export/embed.html?bbox=${s.lng - dd},${s.lat - dd},${s.lng + dd},${s.lat + dd}&layer=mapnik&marker=${s.lat},${s.lng}`;
      }
      $('gmaps').href = `https://maps.google.com/?q=${s.lat},${s.lng}`;
      // أرقام الطوارئ المحلية تعمل من داخل الدولة فقط، نعرضها ليبلّغ بها الأهل من هناك
      $('emerg').innerHTML = c
        ? `<span class="muted">أرقام الطوارئ في ${c.name} (تُطلب من داخل الدولة): إسعاف ${c.ambulance} — شرطة ${c.police}</span>`
        : '';
    }
    drawChart(data.history);

    const a = data.alerts[data.alerts.length - 1];
    if (a && Date.now() - a.t < 6 * 3600 * 1000) {
      $('alertCard').style.display = '';
      $('alertText').textContent = `${ago(a.t)}\n${a.message}`;
      if (a.t > lastAlertSeen) {
        lastAlertSeen = a.t;
        if (navigator.vibrate && navigator.userActivation?.hasBeenActive) navigator.vibrate([500, 200, 500]);
        if ('Notification' in window && Notification.permission === 'granted') new Notification('🆘 تنبيه من رفيق السفر', { body: a.reason });
      }
    }
  } catch (e) {
    $('fresh').textContent = 'لا يوجد اتصال';
    $('fresh').className = 'pill bad';
  }
}

if ('Notification' in window && Notification.permission === 'default') {
  document.addEventListener('click', () => Notification.requestPermission(), { once: true });
}
refresh();
setInterval(refresh, 15000);
