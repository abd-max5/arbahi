// المحرّك: يجمع السوارة والموقع والمراقبة والتنبيهات — يعمل خارج واجهة React
// حتى يستمر في الخلفية أثناء الرحلة.
import { AppState, Vibration } from 'react-native';
import * as SMS from 'expo-sms';
import * as Battery from 'expo-battery';
import { detectGulfCountry, type GulfCountry } from './core/gulf.ts';
import { buildAlertMessage, type Contact } from './core/message.ts';
import {
  DEFAULT_MONITOR, checkSignal, initialMonitorState, isAbnormal, onReading, recentBpm, snooze,
  type MonitorConfig, type Trigger,
} from './core/monitor.ts';
import * as ble from './services/ble.ts';
import * as loc from './services/location.ts';
import * as notify from './services/notify.ts';
import * as server from './services/server.ts';
import { DEFAULT_SETTINGS, loadSettings, loadTrip, saveSettings, saveTrip, type Settings, type Trip } from './services/storage.ts';

export const AUTO_COUNTDOWN_S = 15;
export const SOS_COUNTDOWN_S = 5;
const PUSH_EVERY_MS = 30000;

export type SimMode = 'normal' | 'high' | 'low' | 'lost';
export type AlertState = {
  reason: string;
  kind: Trigger['kind'] | 'sos';
  deadline: number;
  phase: 'countdown' | 'sending' | 'sent';
  message?: string;
  autoSent?: boolean;
};

export type EngineState = {
  ready: boolean;
  settings: Settings;
  trip: Trip | null;
  bpm: number | null;
  abnormal: boolean;
  band: ble.BandStatus | 'sim';
  bandName?: string;
  pos: loc.Position | null;
  country: GulfCountry | null;
  tracking: 'background' | 'foreground' | null;
  alert: AlertState | null;
  sim: SimMode | null;
  log: { t: number; msg: string }[];
};

let state: EngineState = {
  ready: false,
  settings: DEFAULT_SETTINGS,
  trip: null,
  bpm: null,
  abnormal: false,
  band: 'off',
  pos: null,
  country: null,
  tracking: null,
  alert: null,
  sim: null,
  log: [],
};

const monitor = initialMonitorState();
const listeners = new Set<(s: EngineState) => void>();
let bandEverConnected = false;
let lastPushAt = 0;
let simTimer: ReturnType<typeof setInterval> | null = null;
let simBase = 75;

function set(patch: Partial<EngineState>) {
  state = { ...state, ...patch };
  listeners.forEach((l) => l(state));
}

export function getState() {
  return state;
}

export function subscribe(l: (s: EngineState) => void) {
  listeners.add(l);
  return () => { listeners.delete(l); };
}

function log(msg: string) {
  set({ log: [{ t: Date.now(), msg }, ...state.log].slice(0, 100) });
}

function cfg(): MonitorConfig {
  return { ...DEFAULT_MONITOR, high: state.settings.hrHigh, low: state.settings.hrLow };
}

const armed = () => !!state.trip?.active && !state.alert;

// ---------- القراءات ----------
function onHeartRate(bpm: number) {
  const trigger = onReading(monitor, bpm, Date.now(), cfg(), armed());
  set({ bpm, abnormal: isAbnormal(bpm, cfg()) });
  if (trigger) startAlert(trigger.reason, trigger.kind, AUTO_COUNTDOWN_S);
  tick();
}

function onPosition(p: loc.Position) {
  const country = detectGulfCountry(p.lat, p.lng);
  if (country?.code !== state.country?.code && country) log(`أنت الآن في ${country.name}`);
  set({ pos: p, country });
  tick();
}

/** فحص دوري: انقطاع السوارة، انتهاء مهلة التنبيه، تحديث الأهل */
function tick() {
  const now = Date.now();
  if (bandEverConnected) {
    const t = checkSignal(monitor, now, cfg(), armed());
    if (t) startAlert(t.reason, t.kind, AUTO_COUNTDOWN_S);
  }
  if (state.alert?.phase === 'countdown' && now >= state.alert.deadline) {
    sendAlert();
  }
  if (state.trip?.active && now - lastPushAt >= PUSH_EVERY_MS) {
    lastPushAt = now;
    pushStatus();
  }
}

async function pushStatus() {
  const trip = state.trip;
  if (!trip?.id || !trip.active) return;
  let battery: number | null = null;
  try { battery = Math.round((await Battery.getBatteryLevelAsync()) * 100); } catch { /* غير متاح */ }
  // انتهت الرحلة أثناء الانتظار؟ لا نرسل شيئاً
  if (!state.trip?.active || state.trip.id !== trip.id) return;
  try {
    await server.pushStatus(trip, {
      lat: state.pos?.lat, lng: state.pos?.lng, acc: state.pos?.acc,
      hr: recentBpm(monitor, Date.now(), 15000),
      country: state.country?.name ?? null,
      battery,
      band: state.band === 'connected' || state.band === 'sim',
    });
  } catch { /* بدون إنترنت — نحاول المرة القادمة */ }
}

// ---------- التنبيه ----------
function startAlert(reason: string, kind: AlertState['kind'], seconds: number) {
  if (state.alert) return;
  log('تنبيه: ' + reason);
  Vibration.vibrate([0, 500, 250, 500, 250, 500]);
  set({ alert: { reason, kind, deadline: Date.now() + seconds * 1000, phase: 'countdown' } });
  notify.showAlertNotification(
    '⚠️ ' + reason,
    `إذا ما ضغطت «أنا بخير» خلال ${seconds} ثانية بنرسل موقعك ونبضك لأهلك.`,
    true,
  ).catch(() => {});
}

export function imFine() {
  if (!state.alert) return;
  snooze(monitor, Date.now(), cfg());
  notify.clearAlertNotification();
  set({ alert: null });
  log('تم إلغاء التنبيه — أنت بخير');
}

export function sendNow() {
  if (state.alert?.phase === 'countdown') sendAlert();
}

export function closeAlert() {
  snooze(monitor, Date.now(), cfg());
  notify.clearAlertNotification();
  set({ alert: null });
}

export function sos() {
  if (!state.settings.contacts.length) return false;
  if (!state.pos) loc.currentPosition().then((p) => p && onPosition(p));
  startAlert('طلب استغاثة (SOS)', 'sos', SOS_COUNTDOWN_S);
  return true;
}

async function sendAlert() {
  const alert = state.alert;
  if (!alert || alert.phase !== 'countdown') return;
  set({ alert: { ...alert, phase: 'sending' } });

  const fresh = await loc.currentPosition();
  if (fresh) onPosition(fresh);
  const s = state.settings;
  const message = buildAlertMessage({
    name: s.name, age: s.age, medical: s.medical, reason: alert.reason,
    bpm: recentBpm(monitor, Date.now()), pos: state.pos, country: state.country,
    familyLink: server.familyLink(state.trip), at: new Date(),
  });
  const phones = s.contacts.map((c) => c.phone);

  let autoSent = false;
  if (state.trip?.id) {
    try {
      autoSent = (await server.sendServerAlert(state.trip, alert.reason, message, phones)).sent;
    } catch { /* الخادم غير متاح */ }
    lastPushAt = 0;
    tick();
  }

  set({ alert: { ...alert, phase: 'sent', message, autoSent } });
  log(autoSent ? 'أُرسل التنبيه تلقائياً للأهل' : 'التنبيه جاهز للإرسال عبر واتساب/SMS');
  await notify.showAlertNotification(
    autoSent ? '✅ تم إرسال التنبيه لأهلك' : '🆘 افتح التطبيق وأرسل التنبيه لأهلك',
    alert.reason,
    false,
  ).catch(() => {});

  // إذا التطبيق مفتوح ولم يُرسل تلقائياً: نفتح رسالة SMS جاهزة لكل الأهل
  if (!autoSent && AppState.currentState === 'active') openSms().catch(() => {});
}

export async function openSms() {
  const msg = state.alert?.message;
  if (!msg || !(await SMS.isAvailableAsync())) return false;
  await SMS.sendSMSAsync(state.settings.contacts.map((c) => c.phone), msg);
  return true;
}

// ---------- السوارة ----------
ble.setBleHandlers({
  onHeartRate: (bpm) => { if (!state.sim) onHeartRate(bpm); },
  onStatus: (band, bandName) => {
    if (state.sim) return;
    if (band === 'connected') {
      bandEverConnected = true;
      log(`تم ربط السوارة ${bandName ?? ''}`);
    }
    if (band === 'reconnecting') log('انقطع الاتصال بالسوارة… نحاول إعادة الربط');
    set({ band, bandName });
  },
  onError: (msg) => log(msg),
});

export async function connectBand() {
  stopSim();
  await ble.scanAndConnect();
}

export async function disconnectBand() {
  bandEverConnected = false;
  await ble.disconnect();
}

// وضع التجربة بدون سوارة
export function startSim() {
  if (simTimer) return;
  simBase = 75;
  bandEverConnected = true;
  set({ sim: 'normal', band: 'sim', bandName: 'سوارة تجريبية' });
  log('بدأ وضع المحاكاة');
  simTimer = setInterval(() => {
    const mode = state.sim;
    if (mode === 'lost') return tick();
    if (mode === 'high') simBase = Math.min(simBase + 8, 165);
    else if (mode === 'low') simBase = Math.max(simBase - 6, 38);
    else simBase += (75 - simBase) * 0.3;
    onHeartRate(Math.round(simBase + (Math.random() * 6 - 3)));
  }, 1000);
}

export function setSimMode(mode: SimMode) {
  if (state.sim) { set({ sim: mode }); log('محاكاة: ' + mode); }
}

export function stopSim() {
  if (!simTimer) return;
  clearInterval(simTimer);
  simTimer = null;
  bandEverConnected = false;
  set({ sim: null, band: 'off', bandName: undefined, bpm: null, abnormal: false });
}

// ---------- الإعدادات والرحلة ----------
export function updateSettings(patch: Partial<Settings>) {
  const settings = { ...state.settings, ...patch };
  set({ settings });
  saveSettings(settings);
}

export function addContact(c: Contact) {
  updateSettings({ contacts: [...state.settings.contacts, c] });
}

export function removeContact(i: number) {
  updateSettings({ contacts: state.settings.contacts.filter((_, j) => j !== i) });
}

export async function startTrip(): Promise<string | null> {
  if (!state.settings.contacts.length) return 'أضف جهة اتصال واحدة على الأقل من أهلك قبل بدء الرحلة.';
  await notify.setupNotifications().catch(() => false);
  const tracking = await loc.startTracking().catch(() => null);
  if (!tracking) return 'لازم تسمح للتطبيق بالوصول لموقعك حتى نقدر نرسله لأهلك.';

  const trip: Trip = { active: true, startedAt: Date.now() };
  const url = state.settings.serverUrl.trim();
  if (url) {
    try {
      const created = await server.createTrip(url, state.settings.name, state.settings.contacts.map((c) => c.phone));
      Object.assign(trip, {
        id: created.id, ownerKey: created.ownerKey, familyKey: created.familyKey, familyUrl: created.familyUrl, serverUrl: url,
      });
      log('تم إنشاء رابط متابعة للأهل');
    } catch {
      log('الخادم غير متاح — التنبيه سيكون عبر واتساب/SMS من جوالك');
    }
  }
  await saveTrip(trip);
  lastPushAt = 0;
  set({ trip, tracking });
  log(tracking === 'background' ? 'بدأت الرحلة — المراقبة فعّالة حتى والجوال مقفل' : 'بدأت الرحلة — التتبع يعمل والتطبيق مفتوح فقط');
  tick();
  return null;
}

export async function stopTrip() {
  await loc.stopTracking().catch(() => {});
  // نحذف موقعك ونبضك من الخادم بعد انتهاء الرحلة
  if (state.trip?.id) server.deleteTrip(state.trip).catch(() => {});
  const trip = state.trip ? { ...state.trip, active: false } : null;
  await saveTrip(trip);
  set({ trip, tracking: null });
  log('انتهت الرحلة');
}

// ---------- التشغيل ----------
let initialized = false;
export async function init() {
  if (initialized) return;
  initialized = true;
  loc.setLocationListener(onPosition);
  notify.onNotificationAction((action) => {
    if (action === notify.ACTION_IM_FINE) imFine();
    else if (action === notify.ACTION_SEND_NOW) sendNow();
  });
  setInterval(tick, 1000);
  AppState.addEventListener('change', (s) => { if (s === 'active') tick(); });

  const [settings, trip] = await Promise.all([loadSettings(), loadTrip()]);
  set({ settings, trip, ready: true });
  if (trip?.active) {
    const tracking = await loc.startTracking().catch(() => null);
    set({ tracking });
    log('استُؤنفت الرحلة');
  }
}
