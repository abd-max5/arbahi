// ربط السوارة عبر البلوتوث (خدمة النبض القياسية) مع إعادة الاتصال التلقائي
import { PermissionsAndroid, Platform } from 'react-native';
import { BleManager, State, type Device, type Subscription } from 'react-native-ble-plx';
import { Buffer } from 'buffer';
import { HEART_RATE_MEASUREMENT, HEART_RATE_SERVICE, parseHeartRate } from '../core/heartRate.ts';

export type BandStatus = 'off' | 'scanning' | 'connecting' | 'connected' | 'reconnecting';

type Handlers = {
  onHeartRate: (bpm: number) => void;
  onStatus: (status: BandStatus, deviceName?: string) => void;
  onError: (message: string) => void;
};

let manager: BleManager | null = null;
let handlers: Handlers | null = null;
let device: Device | null = null;
let subs: Subscription[] = [];
let wanted = false; // المستخدم يريد البقاء متصلاً
let reconnectTimer: ReturnType<typeof setTimeout> | null = null;

function getManager() {
  if (!manager) {
    manager = new BleManager({
      // يسمح لـ iOS بإعادة تشغيل التطبيق في الخلفية للحفاظ على اتصال السوارة
      restoreStateIdentifier: 'rafiq-band',
      restoreStateFunction: (restored) => {
        const d = restored?.connectedPeripherals?.[0];
        if (d && handlers) {
          wanted = true;
          attach(d.id, d.name ?? undefined).catch(() => scheduleReconnect(d.id, d.name ?? undefined));
        }
      },
    });
  }
  return manager;
}

export function setBleHandlers(h: Handlers) {
  handlers = h;
}

async function requestAndroidPermissions(): Promise<boolean> {
  if (Platform.OS !== 'android') return true;
  if (Platform.Version >= 31) {
    const res = await PermissionsAndroid.requestMultiple([
      PermissionsAndroid.PERMISSIONS.BLUETOOTH_SCAN,
      PermissionsAndroid.PERMISSIONS.BLUETOOTH_CONNECT,
    ]);
    return Object.values(res).every((v) => v === PermissionsAndroid.RESULTS.GRANTED);
  }
  const res = await PermissionsAndroid.request(PermissionsAndroid.PERMISSIONS.ACCESS_FINE_LOCATION);
  return res === PermissionsAndroid.RESULTS.GRANTED;
}

async function waitPoweredOn(m: BleManager): Promise<boolean> {
  const st = await m.state();
  if (st === State.PoweredOn) return true;
  return new Promise((resolve) => {
    const timer = setTimeout(() => { sub.remove(); resolve(false); }, 8000);
    const sub = m.onStateChange((s) => {
      if (s === State.PoweredOn) { clearTimeout(timer); sub.remove(); resolve(true); }
    }, true);
  });
}

/** يبحث عن أقرب سوارة تبث النبض ويتصل بها */
export async function scanAndConnect(): Promise<void> {
  if (!(await requestAndroidPermissions())) {
    handlers?.onError('لازم تسمح للتطبيق باستخدام البلوتوث');
    return;
  }
  const m = getManager();
  if (!(await waitPoweredOn(m))) {
    handlers?.onError('شغّل البلوتوث في الجوال ثم حاول مرة ثانية');
    return;
  }
  wanted = true;
  handlers?.onStatus('scanning');
  let found = false;
  const stopTimer = setTimeout(() => {
    if (!found) {
      m.stopDeviceScan();
      handlers?.onStatus('off');
      handlers?.onError('ما لقينا سوارة. تأكد إنها قريبة ومشغّلة وفي وضع بث النبض.');
    }
  }, 20000);
  await m.startDeviceScan([HEART_RATE_SERVICE], null, (err, d) => {
    if (err) {
      clearTimeout(stopTimer);
      handlers?.onStatus('off');
      handlers?.onError('خطأ في البحث: ' + err.message);
      return;
    }
    if (!d || found) return;
    found = true;
    clearTimeout(stopTimer);
    m.stopDeviceScan();
    attach(d.id, d.name ?? d.localName ?? undefined).catch((e) => {
      handlers?.onError('تعذّر الاتصال بالسوارة: ' + e.message);
      scheduleReconnect(d.id, d.name ?? undefined);
    });
  });
}

async function attach(id: string, name?: string) {
  const m = getManager();
  handlers?.onStatus('connecting', name);
  clearSubs();
  const d = await m.connectToDevice(id, { autoConnect: Platform.OS === 'android' ? false : undefined });
  await d.discoverAllServicesAndCharacteristics();
  device = d;
  subs.push(
    m.onDeviceDisconnected(id, () => {
      device = null;
      if (wanted) {
        handlers?.onStatus('reconnecting', name);
        scheduleReconnect(id, name);
      } else {
        handlers?.onStatus('off');
      }
    }),
    d.monitorCharacteristicForService(HEART_RATE_SERVICE, HEART_RATE_MEASUREMENT, (err, ch) => {
      if (err || !ch?.value) return;
      const bpm = parseHeartRate(new Uint8Array(Buffer.from(ch.value, 'base64')));
      if (bpm != null) handlers?.onHeartRate(bpm);
    }),
  );
  handlers?.onStatus('connected', d.name ?? name);
}

function scheduleReconnect(id: string, name?: string) {
  if (reconnectTimer) clearTimeout(reconnectTimer);
  reconnectTimer = setTimeout(() => {
    if (!wanted) return;
    attach(id, name).catch(() => scheduleReconnect(id, name));
  }, 5000);
}

function clearSubs() {
  subs.forEach((s) => s.remove());
  subs = [];
}

export async function disconnect() {
  wanted = false;
  if (reconnectTimer) clearTimeout(reconnectTimer);
  clearSubs();
  if (device) {
    try { await device.cancelConnection(); } catch { /* متصل مسبقاً */ }
  }
  device = null;
  handlers?.onStatus('off');
}
