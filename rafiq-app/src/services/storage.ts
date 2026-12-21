import AsyncStorage from '@react-native-async-storage/async-storage';
import type { Contact } from '../core/message.ts';
import { DEFAULT_SERVER_URL } from '../config.ts';

export type Settings = {
  name: string;
  age: string;
  medical: string;
  contacts: Contact[];
  hrHigh: number;
  hrLow: number;
  serverUrl: string;
};

export type Trip = {
  active: boolean;
  startedAt: number;
  id?: string;
  ownerKey?: string;
  familyKey?: string;
  serverUrl?: string;
  familyUrl?: string;
};

export const DEFAULT_SETTINGS: Settings = {
  name: '',
  age: '',
  medical: '',
  contacts: [],
  hrHigh: 140,
  hrLow: 45,
  serverUrl: DEFAULT_SERVER_URL,
};

const K_SETTINGS = 'rafiq.settings';
const K_TRIP = 'rafiq.trip';

export async function loadSettings(): Promise<Settings> {
  try {
    const raw = await AsyncStorage.getItem(K_SETTINGS);
    const saved = raw ? JSON.parse(raw) : {};
    // إعداد قديم بعنوان فارغ: نستخدم الخادم الافتراضي
    return { ...DEFAULT_SETTINGS, ...saved, serverUrl: saved.serverUrl || DEFAULT_SETTINGS.serverUrl };
  } catch {
    return { ...DEFAULT_SETTINGS };
  }
}

export const saveSettings = (s: Settings) => AsyncStorage.setItem(K_SETTINGS, JSON.stringify(s));

export async function loadTrip(): Promise<Trip | null> {
  try {
    const raw = await AsyncStorage.getItem(K_TRIP);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

export const saveTrip = (t: Trip | null) =>
  t ? AsyncStorage.setItem(K_TRIP, JSON.stringify(t)) : AsyncStorage.removeItem(K_TRIP);
