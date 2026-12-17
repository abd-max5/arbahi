import AsyncStorage from '@react-native-async-storage/async-storage';
import type { Contact } from '../core/message.ts';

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
};

export const DEFAULT_SETTINGS: Settings = {
  name: '',
  age: '',
  medical: '',
  contacts: [],
  hrHigh: 140,
  hrLow: 45,
  serverUrl: process.env.EXPO_PUBLIC_SERVER_URL ?? '',
};

const K_SETTINGS = 'rafiq.settings';
const K_TRIP = 'rafiq.trip';

export async function loadSettings(): Promise<Settings> {
  try {
    const raw = await AsyncStorage.getItem(K_SETTINGS);
    return { ...DEFAULT_SETTINGS, ...(raw ? JSON.parse(raw) : {}) };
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
