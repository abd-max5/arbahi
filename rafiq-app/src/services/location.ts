// تتبع الموقع — يعمل في الخلفية أثناء الرحلة (خدمة أمامية في أندرويد، وضع الخلفية في iOS)
import * as Location from 'expo-location';
import * as TaskManager from 'expo-task-manager';

export const LOCATION_TASK = 'rafiq-location';

export type Position = { lat: number; lng: number; acc: number | null; at: number };
type Listener = (p: Position) => void;

let listener: Listener | null = null;
let foregroundSub: Location.LocationSubscription | null = null;

const toPosition = (l: Location.LocationObject): Position => ({
  lat: l.coords.latitude,
  lng: l.coords.longitude,
  acc: l.coords.accuracy,
  at: l.timestamp,
});

// لازم تعريف المهمة على مستوى الملف حتى يجدها النظام عند تشغيل التطبيق في الخلفية
TaskManager.defineTask<{ locations: Location.LocationObject[] }>(LOCATION_TASK, async ({ data, error }) => {
  if (error || !data?.locations?.length) return;
  const last = data.locations[data.locations.length - 1];
  listener?.(toPosition(last));
});

export function setLocationListener(l: Listener) {
  listener = l;
}

/** يطلب الصلاحيات ويبدأ التتبع. يرجع 'background' أو 'foreground' أو null عند الرفض */
export async function startTracking(): Promise<'background' | 'foreground' | null> {
  const fg = await Location.requestForegroundPermissionsAsync();
  if (fg.status !== 'granted') return null;

  let bgGranted = false;
  try {
    bgGranted = (await Location.requestBackgroundPermissionsAsync()).status === 'granted';
  } catch { /* غير متاح */ }

  if (bgGranted) {
    if (!(await Location.hasStartedLocationUpdatesAsync(LOCATION_TASK).catch(() => false))) {
      await Location.startLocationUpdatesAsync(LOCATION_TASK, {
        accuracy: Location.Accuracy.High,
        timeInterval: 30000,
        distanceInterval: 25,
        showsBackgroundLocationIndicator: true,
        pausesUpdatesAutomatically: false,
        activityType: Location.ActivityType.Other,
        foregroundService: {
          notificationTitle: 'رفيق السفر يرافقك',
          notificationBody: 'مراقبة النبض والموقع فعّالة لطمأنة أهلك',
          notificationColor: '#0f6b5c',
          killServiceOnDestroy: false,
        },
      });
    }
    return 'background';
  }

  // بدون صلاحية الخلفية: نتتبع فقط والتطبيق مفتوح
  foregroundSub?.remove();
  foregroundSub = await Location.watchPositionAsync(
    { accuracy: Location.Accuracy.High, timeInterval: 15000, distanceInterval: 20 },
    (l) => listener?.(toPosition(l)),
  );
  return 'foreground';
}

export async function stopTracking() {
  foregroundSub?.remove();
  foregroundSub = null;
  if (await Location.hasStartedLocationUpdatesAsync(LOCATION_TASK).catch(() => false)) {
    await Location.stopLocationUpdatesAsync(LOCATION_TASK);
  }
}

/** موقع حالي دقيق (يُستخدم لحظة إرسال التنبيه) */
export async function currentPosition(): Promise<Position | null> {
  try {
    const l = await Promise.race([
      Location.getCurrentPositionAsync({ accuracy: Location.Accuracy.High }),
      new Promise<null>((r) => setTimeout(() => r(null), 8000)),
    ]);
    if (l) return toPosition(l);
  } catch { /* نرجع لآخر موقع معروف */ }
  const last = await Location.getLastKnownPositionAsync().catch(() => null);
  return last ? toPosition(last) : null;
}
