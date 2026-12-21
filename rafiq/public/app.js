// رفيق السفر — منطق تطبيق المسافر
(() => {
  const $ = (id) => document.getElementById(id);
  const ABNORMAL_SECONDS = 20;      // مدة استمرار النبض غير الطبيعي قبل التنبيه
  const SIGNAL_LOSS_SECONDS = 120;  // انقطاع إشارة السوارة أثناء الرحلة
  const AUTO_COUNTDOWN = 15;        // مهلة «أنا بخير»
  const SOS_COUNTDOWN = 5;
  const COOLDOWN_MS = 3 * 60 * 1000; // بعد الإلغاء لا نعيد التنبيه التلقائي فوراً
  const PUSH_EVERY_MS = 30 * 1000;

  // ---------- التخزين ----------
  const settings = Object.assign(
    { name: '', age: '', medical: '', contacts: [], hrHigh: 140, hrLow: 45 },
    JSON.parse(localStorage.getItem('rafiq.settings') || '{}')
  );
  let trip = JSON.parse(localStorage.getItem('rafiq.trip') || 'null');
  const saveSettings = () => localStorage.setItem('rafiq.settings', JSON.stringify(settings));
  const saveTrip = () => localStorage.setItem('rafiq.trip', JSON.stringify(trip));

  // ---------- الحالة ----------
  const state = {
    hr: null, lastHrAt: 0, bandConnected: false, bandEverConnected: false,
    pos: null, country: null, watchId: null, abnormalSince: null,
    alerting: false, cooldownUntil: 0, sim: null, simMode: 'normal',
    battery: null, wakeLock: null, pushTimer: null, serverAutoSend: false,
  };

  function log(msg) {
    const li = document.createElement('li');
    li.textContent = `${new Date().toLocaleTimeString('ar-SA')} — ${msg}`;
    $('log').prepend(li);
  }

  // ---------- الإعدادات في الواجهة ----------
  function bindField(id, key, num) {
    const el = $(id);
    el.value = settings[key] ?? '';
    el.addEventListener('change', () => {
      settings[key] = num ? Number(el.value) : el.value.trim();
      saveSettings();
    });
  }
  bindField('name', 'name'); bindField('age', 'age'); bindField('medical', 'medical');
  bindField('hrHigh', 'hrHigh', true); bindField('hrLow', 'hrLow', true);

  function normalizePhone(p) {
    let s = String(p).replace(/[^\d+]/g, '');
    if (s.startsWith('00')) s = '+' + s.slice(2);
    return s;
  }

  function renderContacts() {
    const box = $('contacts');
    box.innerHTML = '';
    if (!settings.contacts.length) {
      box.innerHTML = '<p class="muted">لم تُضف أحداً بعد. أضف على الأقل شخصاً واحداً من أهلك.</p>';
      return;
    }
    settings.contacts.forEach((c, i) => {
      const row = document.createElement('div');
      row.className = 'contact';
      const span = document.createElement('span');
      span.innerHTML = `<strong></strong> <span class="muted" dir="ltr"></span>`;
      span.querySelector('strong').textContent = c.name;
      span.querySelector('.muted').textContent = c.phone;
      const del = document.createElement('button');
      del.className = 'ghost';
      del.textContent = 'حذف';
      del.onclick = () => { settings.contacts.splice(i, 1); saveSettings(); renderContacts(); };
      row.append(span, del);
      box.append(row);
    });
  }
  $('addContact').onclick = () => {
    const name = $('cName').value.trim();
    const phone = normalizePhone($('cPhone').value);
    if (!name || !/^\+\d{8,15}$/.test(phone)) {
      alert('اكتب الاسم ورقم الجوال مع رمز الدولة، مثال: +966512345678');
      return;
    }
    settings.contacts.push({ name, phone });
    saveSettings();
    $('cName').value = ''; $('cPhone').value = '';
    renderContacts();
  };
  renderContacts();

  // ---------- النبض ----------
  function onHeartRate(bpm) {
    state.hr = bpm;
    state.lastHrAt = Date.now();
    $('hr').textContent = bpm;
    $('hrBox').parentElement.classList.add('beating');
    const abnormal = bpm > settings.hrHigh || bpm < settings.hrLow;
    $('hrBox').classList.toggle('alarm', abnormal);
    if (abnormal) {
      if (!state.abnormalSince) {
        state.abnormalSince = Date.now();
        log(`نبض غير طبيعي: ${bpm}`);
      } else if (Date.now() - state.abnormalSince >= ABNORMAL_SECONDS * 1000 && canAutoAlert()) {
        const reason = bpm > settings.hrHigh
          ? `نبض مرتفع (${bpm} نبضة/دقيقة) لأكثر من ${ABNORMAL_SECONDS} ثانية`
          : `نبض منخفض (${bpm} نبضة/دقيقة) لأكثر من ${ABNORMAL_SECONDS} ثانية`;
        startAlert(reason, AUTO_COUNTDOWN);
      }
    } else {
      state.abnormalSince = null;
    }
  }

  function canAutoAlert() {
    return trip && trip.active && !state.alerting && Date.now() > state.cooldownUntil;
  }

  function setBand(connected, label) {
    state.bandConnected = connected;
    if (connected) state.bandEverConnected = true;
    $('bandState').textContent = label;
    if (!connected) $('hrBox').parentElement.classList.remove('beating');
  }

  // ربط السوارة عبر Web Bluetooth (خدمة النبض القياسية 0x180D)
  async function connectBand() {
    if (!navigator.bluetooth) {
      alert('المتصفح لا يدعم البلوتوث. استخدم Chrome على أندرويد أو الكمبيوتر، أو جرّب وضع المحاكاة.');
      return;
    }
    try {
      stopSim();
      const device = await navigator.bluetooth.requestDevice({ filters: [{ services: ['heart_rate'] }], optionalServices: ['battery_service'] });
      device.addEventListener('gattserverdisconnected', () => {
        setBand(false, 'انقطع الاتصال بالسوارة… نحاول إعادة الربط');
        log('انقطع الاتصال بالسوارة');
        setTimeout(() => attach(device).catch(() => {}), 3000);
      });
      await attach(device);
    } catch (e) {
      if (e.name !== 'NotFoundError') log('تعذّر ربط السوارة: ' + e.message);
    }
  }

  async function attach(device) {
    const server = await device.gatt.connect();
    const service = await server.getPrimaryService('heart_rate');
    const ch = await service.getCharacteristic('heart_rate_measurement');
    ch.addEventListener('characteristicvaluechanged', (ev) => {
      const v = ev.target.value;
      const flags = v.getUint8(0);
      const bpm = flags & 1 ? v.getUint16(1, true) : v.getUint8(1);
      if (bpm > 0) onHeartRate(bpm);
    });
    await ch.startNotifications();
    setBand(true, `متصلة: ${device.name || 'سوارة'}`);
    log(`تم ربط السوارة ${device.name || ''}`);
  }

  // وضع المحاكاة للتجربة بدون سوارة
  function startSim() {
    stopSim();
    state.simMode = 'normal';
    setBand(true, 'محاكاة — سوارة تجريبية');
    log('بدأ وضع المحاكاة');
    let base = 75;
    state.sim = setInterval(() => {
      if (state.simMode === 'high') base = Math.min(base + 8, 165);
      else if (state.simMode === 'low') base = Math.max(base - 6, 38);
      else if (state.simMode === 'lost') return; // لا قراءات
      else base += (75 - base) * 0.3;
      onHeartRate(Math.round(base + (Math.random() * 6 - 3)));
    }, 1000);
    $('simBtn').textContent = 'إيقاف المحاكاة';
    renderSimControls(true);
  }
  function stopSim() {
    if (!state.sim) return;
    clearInterval(state.sim);
    state.sim = null;
    setBand(false, 'السوارة غير متصلة');
    $('simBtn').textContent = 'وضع التجربة (محاكاة)';
    renderSimControls(false);
  }
  function renderSimControls(show) {
    let box = $('simControls');
    if (!show) { if (box) box.remove(); return; }
    if (box) return;
    box = document.createElement('div');
    box.id = 'simControls';
    box.className = 'row';
    box.style.marginTop = '10px';
    [['normal', 'نبض طبيعي'], ['high', 'نبض مرتفع'], ['low', 'نبض منخفض'], ['lost', 'نزع السوارة']].forEach(([mode, label]) => {
      const b = document.createElement('button');
      b.className = 'ghost';
      b.textContent = label;
      b.onclick = () => { state.simMode = mode; log('محاكاة: ' + label); };
      box.append(b);
    });
    $('simBtn').parentElement.after(box);
  }
  $('connectBtn').onclick = connectBand;
  $('simBtn').onclick = () => (state.sim ? stopSim() : startSim());

  // ---------- الموقع ----------
  function onPosition(p) {
    state.pos = { lat: p.coords.latitude, lng: p.coords.longitude, acc: Math.round(p.coords.accuracy) };
    $('coords').textContent = `${state.pos.lat.toFixed(5)}, ${state.pos.lng.toFixed(5)} (±${state.pos.acc}م)`;
    const c = detectGulfCountry(state.pos.lat, state.pos.lng);
    if ((c && c.code) !== (state.country && state.country.code)) {
      state.country = c;
      if (c) log(`أنت الآن في ${c.name}`);
      renderCountry();
    }
  }
  function renderCountry() {
    const c = state.country;
    $('countryFlag').textContent = c ? c.flag : '🌍';
    $('countryName').textContent = c ? c.name : 'خارج دول الخليج';
    $('emergCountry').textContent = c ? c.name : 'دول الخليج';
    const box = $('emerg');
    box.innerHTML = '';
    const list = c
      ? [['🚑 الإسعاف', c.ambulance], ['🚓 الشرطة', c.police], ['☎️ الطوارئ الموحد', c.emergency]]
      : [['☎️ طوارئ دولي (GSM)', '112']];
    // دمج الخدمات التي تشترك في نفس الرقم (مثلاً البحرين: 999 للجميع)
    const byNum = new Map();
    list.forEach(([label, num]) => byNum.set(num, byNum.has(num) ? `${byNum.get(num)} / ${label}` : label));
    byNum.forEach((label, num) => {
      const a = document.createElement('a');
      a.href = 'tel:' + num;
      a.textContent = `${label}: ${num}`;
      box.append(a);
    });
  }
  function startLocation() {
    if (!navigator.geolocation) { log('الجهاز لا يدعم تحديد الموقع'); return; }
    if (state.watchId != null) return;
    state.watchId = navigator.geolocation.watchPosition(onPosition, (e) => log('تعذّر تحديد الموقع: ' + e.message), {
      enableHighAccuracy: true, maximumAge: 10000, timeout: 30000,
    });
  }
  function stopLocation() {
    if (state.watchId != null) navigator.geolocation.clearWatch(state.watchId);
    state.watchId = null;
  }
  function freshPosition() {
    return new Promise((resolve) => {
      if (!navigator.geolocation) return resolve();
      navigator.geolocation.getCurrentPosition((p) => { onPosition(p); resolve(); }, () => resolve(), {
        enableHighAccuracy: true, timeout: 8000, maximumAge: 0,
      });
    });
  }

  // ---------- الرحلة والخادم ----------
  // عنوان الخادم: نفس الموقع افتراضياً، أو من config.js عند الرفع على GitHub Pages
  const API_BASE = (window.RAFIQ_API_BASE || '').replace(/\/+$/, '');
  const familyLink = () => {
    if (!trip || !trip.id) return null;
    if (trip.familyUrl) return trip.familyUrl;
    return new URL(`family.html?trip=${trip.id}&k=${trip.familyKey}`, location.href).href;
  };

  async function api(path, body) {
    const r = await fetch(API_BASE + path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Owner-Key': (trip && trip.ownerKey) || '' },
      body: JSON.stringify(body || {}),
    });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    return r.json();
  }

  async function pushStatus() {
    if (!trip || !trip.id || !trip.active) return;
    try {
      await api(`/api/trips/${trip.id}/status`, {
        lat: state.pos && state.pos.lat, lng: state.pos && state.pos.lng, acc: state.pos && state.pos.acc,
        hr: Date.now() - state.lastHrAt < 15000 ? state.hr : null,
        country: state.country && state.country.name, battery: state.battery, band: state.bandConnected,
      });
    } catch (e) { /* بدون إنترنت — نحاول المرة القادمة */ }
  }

  async function startTrip() {
    if (!settings.contacts.length) {
      alert('أضف جهة اتصال واحدة على الأقل من أهلك قبل بدء الرحلة.');
      return;
    }
    trip = { active: true, startedAt: Date.now() };
    try {
      const r = await api('/api/trips', { name: settings.name, phones: settings.contacts.map((c) => c.phone) });
      Object.assign(trip, r);
      log('تم إنشاء رابط متابعة للأهل');
    } catch (e) {
      log('الخادم غير متاح — سيعمل التطبيق بإرسال واتساب/SMS من جوالك فقط');
    }
    saveTrip();
    resumeTrip();
  }

  function resumeTrip() {
    startLocation();
    clearInterval(state.pushTimer);
    state.pushTimer = setInterval(pushStatus, PUSH_EVERY_MS);
    setTimeout(pushStatus, 3000);
    keepAwake();
    renderTrip();
    log('بدأت الرحلة — المراقبة فعّالة');
  }

  function stopTrip() {
    if (!confirm('إنهاء الرحلة وإيقاف المراقبة؟')) return;
    trip.active = false;
    // نحذف موقعك ونبضك من الخادم بعد انتهاء الرحلة
    if (trip.id) fetch(`${API_BASE}/api/trips/${trip.id}`, { method: 'DELETE', headers: { 'X-Owner-Key': trip.ownerKey } }).catch(() => {});
    saveTrip();
    clearInterval(state.pushTimer);
    stopLocation();
    if (state.wakeLock) state.wakeLock.release().catch(() => {});
    renderTrip();
    log('انتهت الرحلة');
  }

  function renderTrip() {
    const active = trip && trip.active;
    $('tripBtn').textContent = active ? '⏹ أنهِ الرحلة' : '▶️ ابدأ الرحلة';
    $('tripPill').textContent = active ? 'المراقبة فعّالة' : 'الرحلة متوقفة';
    $('tripPill').className = 'pill' + (active ? '' : ' off');
    $('shareBtn').disabled = !(active && familyLink());
    $('tripInfo').textContent = active
      ? (familyLink() ? 'شارك رابط المتابعة مع أهلك ليشوفوا موقعك ونبضك مباشرة.' : 'المراقبة فعّالة. عند أي تنبيه سيُجهّز التطبيق رسالة واتساب/SMS لأهلك.')
      : 'عند بدء الرحلة يبدأ تتبع الموقع ومراقبة النبض، ويُحدَّث رابط المتابعة لأهلك كل 30 ثانية.';
  }

  $('tripBtn').onclick = () => (trip && trip.active ? stopTrip() : startTrip());
  $('shareBtn').onclick = async () => {
    const text = `أنا مسافر وهذا رابط متابعة موقعي ونبضي مباشرة عبر رفيق السفر:\n${familyLink()}`;
    if (navigator.share) {
      try { await navigator.share({ title: 'رفيق السفر', text }); return; } catch (e) { /* أُلغي */ }
    }
    const c = settings.contacts[0];
    window.open(`https://wa.me/${c.phone.replace('+', '')}?text=${encodeURIComponent(text)}`, '_blank');
  };

  async function keepAwake() {
    try {
      if ('wakeLock' in navigator) state.wakeLock = await navigator.wakeLock.request('screen');
    } catch (e) { /* غير مدعوم */ }
  }
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible' && trip && trip.active) keepAwake();
  });

  // ---------- التنبيه ----------
  let countdownTimer = null;

  function startAlert(reason, seconds) {
    if (state.alerting) return;
    state.alerting = true;
    log('تنبيه: ' + reason);
    if (navigator.vibrate) navigator.vibrate([400, 200, 400, 200, 400]);
    beep();
    $('ovTitle').textContent = '⚠️ ' + reason;
    $('ovText').textContent = 'سيتم إرسال موقعك ونبضك لأهلك';
    $('ovActions').innerHTML = '';
    $('okBtn').style.display = '';
    $('closeOv').style.display = 'none';
    $('overlay').classList.add('show');
    let left = seconds;
    $('ovCount').textContent = left;
    clearInterval(countdownTimer);
    countdownTimer = setInterval(() => {
      left -= 1;
      $('ovCount').textContent = left;
      if (left % 3 === 0) beep();
      if (left <= 0) {
        clearInterval(countdownTimer);
        sendAlert(reason);
      }
    }, 1000);
  }

  $('okBtn').onclick = () => {
    clearInterval(countdownTimer);
    state.alerting = false;
    state.abnormalSince = null;
    state.cooldownUntil = Date.now() + COOLDOWN_MS;
    $('overlay').classList.remove('show');
    log('تم إلغاء التنبيه — أنت بخير');
  };
  $('closeOv').onclick = () => {
    state.alerting = false;
    state.abnormalSince = null;
    state.cooldownUntil = Date.now() + COOLDOWN_MS;
    $('overlay').classList.remove('show');
  };

  $('sosBtn').onclick = () => {
    if (!settings.contacts.length) { alert('أضف جهة اتصال من أهلك أولاً.'); return; }
    startLocation();
    startAlert('طلب استغاثة (SOS)', SOS_COUNTDOWN);
  };

  function buildMessage(reason) {
    const c = state.country;
    const lines = [
      '🆘 تنبيه من رفيق السفر',
      `${settings.name || 'المسافر'}${settings.age ? ` (${settings.age} سنة)` : ''} قد يحتاج مساعدة.`,
      `السبب: ${reason}`,
    ];
    if (state.hr && Date.now() - state.lastHrAt < 30000) lines.push(`النبض: ${state.hr} نبضة/دقيقة`);
    else lines.push('النبض: لا توجد قراءة حديثة من السوارة');
    if (state.pos) {
      lines.push(`الموقع: https://maps.google.com/?q=${state.pos.lat.toFixed(6)},${state.pos.lng.toFixed(6)} (دقة ±${state.pos.acc}م)`);
    } else {
      lines.push('الموقع: تعذّر تحديده');
    }
    if (c) lines.push(`الدولة: ${c.name} — الإسعاف ${c.ambulance}، الشرطة ${c.police}`);
    if (settings.medical) lines.push(`ملاحظات صحية: ${settings.medical}`);
    if (familyLink()) lines.push(`متابعة مباشرة: ${familyLink()}`);
    lines.push(`الوقت: ${new Date().toLocaleString('ar-SA')}`);
    return lines.join('\n');
  }

  async function sendAlert(reason) {
    $('okBtn').style.display = 'none';
    $('ovCount').textContent = '📤';
    $('ovText').textContent = 'جاري تحديد موقعك وإرسال التنبيه…';
    await freshPosition();
    const message = buildMessage(reason);
    const phones = settings.contacts.map((c) => c.phone);

    let autoSent = false;
    if (trip && trip.id) {
      try {
        const r = await api(`/api/trips/${trip.id}/alert`, { reason, message, phones });
        autoSent = r.sent;
        pushStatus();
      } catch (e) { /* بدون خادم */ }
    }

    $('ovText').textContent = autoSent
      ? '✅ تم إرسال التنبيه لأهلك تلقائياً. أرسل أيضاً عبر واتساب للتأكيد:'
      : 'اضغط لإرسال التنبيه لأهلك فوراً:';
    log(autoSent ? 'أُرسل التنبيه تلقائياً للأهل' : 'التنبيه جاهز للإرسال عبر واتساب/SMS');

    const actions = $('ovActions');
    actions.innerHTML = '';
    const enc = encodeURIComponent(message);
    settings.contacts.forEach((c) => {
      const a = document.createElement('a');
      a.href = `https://wa.me/${c.phone.replace('+', '')}?text=${enc}`;
      a.target = '_blank';
      a.textContent = `💬 واتساب إلى ${c.name}`;
      actions.append(a);
    });
    const sms = document.createElement('a');
    sms.href = `sms:${phones.join(',')}?&body=${enc}`;
    sms.textContent = '✉️ رسالة SMS للجميع';
    actions.append(sms);
    const call = document.createElement('a');
    const num = state.country ? state.country.ambulance : '112';
    call.href = 'tel:' + num;
    call.textContent = `🚑 اتصل بالإسعاف (${num})`;
    actions.append(call);
    $('closeOv').style.display = '';

    if ('Notification' in window && Notification.permission === 'granted') {
      new Notification('رفيق السفر', { body: autoSent ? 'تم إرسال التنبيه لأهلك' : 'افتح التطبيق لإرسال التنبيه' });
    }
  }

  function beep() {
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)();
      const o = ctx.createOscillator();
      o.frequency.value = 880;
      o.connect(ctx.destination);
      o.start();
      o.stop(ctx.currentTime + 0.3);
    } catch (e) { /* بدون صوت */ }
  }

  // مراقبة انقطاع إشارة السوارة أثناء الرحلة
  setInterval(() => {
    if (!state.bandEverConnected || !canAutoAlert()) return;
    const silent = (Date.now() - state.lastHrAt) / 1000;
    if (state.lastHrAt && silent >= SIGNAL_LOSS_SECONDS) {
      startAlert(`انقطعت قراءة النبض من السوارة منذ ${Math.round(silent / 60)} دقيقة`, AUTO_COUNTDOWN);
    }
  }, 5000);

  // ---------- متفرقات ----------
  if (navigator.getBattery) {
    navigator.getBattery().then((b) => {
      const upd = () => { state.battery = Math.round(b.level * 100); };
      upd();
      b.addEventListener('levelchange', upd);
    });
  }
  if ('Notification' in window && Notification.permission === 'default') {
    document.addEventListener('click', () => Notification.requestPermission(), { once: true });
  }
  if ('serviceWorker' in navigator && location.protocol !== 'file:') {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }

  renderCountry();
  if (trip && trip.active) resumeTrip(); else renderTrip();

  // للاختبار فقط
  window.__rafiq = { state, settings, onHeartRate, startAlert, buildMessage, onPosition };
})();
