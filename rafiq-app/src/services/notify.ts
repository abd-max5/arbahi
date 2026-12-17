// إشعارات التنبيه مع زر «أنا بخير» يعمل حتى والجوال مقفل
import { Platform } from 'react-native';
import * as Notifications from 'expo-notifications';

export const ALERT_CATEGORY = 'rafiq-alert';
export const ACTION_IM_FINE = 'im-fine';
export const ACTION_SEND_NOW = 'send-now';
const CHANNEL = 'rafiq-alerts';
const ALERT_ID = 'rafiq-current-alert';

Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowBanner: true,
    shouldShowList: true,
    shouldPlaySound: true,
    shouldSetBadge: false,
  }),
});

export async function setupNotifications(): Promise<boolean> {
  if (Platform.OS === 'android') {
    await Notifications.setNotificationChannelAsync(CHANNEL, {
      name: 'تنبيهات الطوارئ',
      importance: Notifications.AndroidImportance.MAX,
      vibrationPattern: [0, 500, 250, 500, 250, 500],
      lockscreenVisibility: Notifications.AndroidNotificationVisibility.PUBLIC,
      bypassDnd: true,
      sound: 'default',
    });
  }
  await Notifications.setNotificationCategoryAsync(ALERT_CATEGORY, [
    { identifier: ACTION_IM_FINE, buttonTitle: '✅ أنا بخير', options: { opensAppToForeground: false } },
    { identifier: ACTION_SEND_NOW, buttonTitle: '🆘 أرسل الآن', options: { opensAppToForeground: true, isDestructive: true } },
  ]);
  const cur = await Notifications.getPermissionsAsync();
  if (cur.granted) return true;
  const req = await Notifications.requestPermissionsAsync();
  return req.granted;
}

export async function showAlertNotification(title: string, body: string, withActions: boolean) {
  await Notifications.scheduleNotificationAsync({
    identifier: ALERT_ID,
    content: {
      title,
      body,
      sound: 'default',
      categoryIdentifier: withActions ? ALERT_CATEGORY : undefined,
      interruptionLevel: 'timeSensitive',
      priority: Notifications.AndroidNotificationPriority.MAX,
      sticky: withActions,
    },
    trigger: Platform.OS === 'android' ? { channelId: CHANNEL } : null,
  });
}

export async function clearAlertNotification() {
  await Notifications.dismissNotificationAsync(ALERT_ID).catch(() => {});
  await Notifications.cancelScheduledNotificationAsync(ALERT_ID).catch(() => {});
}

export function onNotificationAction(cb: (action: string) => void) {
  const sub = Notifications.addNotificationResponseReceivedListener((res) => {
    if (res.notification.request.content.categoryIdentifier === ALERT_CATEGORY || res.notification.request.identifier === ALERT_ID) {
      cb(res.actionIdentifier);
    }
  });
  return () => sub.remove();
}
