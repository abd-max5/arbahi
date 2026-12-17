// دول الخليج وأرقام الطوارئ — التحديد بالموقع تقريبي (مربعات حدودية)
// الترتيب مهم: الدول الصغيرة أولاً حتى لا تبتلعها مربعات الدول الكبيرة.
export type GulfCountry = {
  code: 'BH' | 'QA' | 'KW' | 'AE' | 'OM' | 'SA';
  name: string;
  flag: string;
  emergency: string;
  ambulance: string;
  police: string;
  box: (lat: number, lng: number) => boolean;
};

export const GULF: GulfCountry[] = [
  { code: 'BH', name: 'البحرين', flag: '🇧🇭', emergency: '999', ambulance: '999', police: '999',
    box: (la, ln) => la >= 25.55 && la <= 26.35 && ln >= 50.35 && ln <= 50.85 },
  { code: 'QA', name: 'قطر', flag: '🇶🇦', emergency: '999', ambulance: '999', police: '999',
    box: (la, ln) => la >= 24.45 && la <= 26.2 && ln >= 50.7 && ln <= 51.7 },
  { code: 'KW', name: 'الكويت', flag: '🇰🇼', emergency: '112', ambulance: '112', police: '112',
    box: (la, ln) => la >= 28.5 && la <= 30.1 && ln >= 46.5 && ln <= 48.5 },
  { code: 'AE', name: 'الإمارات', flag: '🇦🇪', emergency: '999', ambulance: '998', police: '999',
    box: (la, ln) => la >= 22.6 && la <= 26.1 && ln >= 51.5 && ln <= 56.4 },
  { code: 'OM', name: 'عُمان', flag: '🇴🇲', emergency: '9999', ambulance: '9999', police: '9999',
    box: (la, ln) => la >= 16.6 && la <= 26.4 && ln <= 59.9 && ln >= (la < 19.5 ? 52.0 : 55.4) },
  { code: 'SA', name: 'السعودية', flag: '🇸🇦', emergency: '911', ambulance: '997', police: '999',
    box: (la, ln) => la >= 16.3 && la <= 32.2 && ln >= 34.5 && ln <= 55.7 },
];

export function detectGulfCountry(lat?: number | null, lng?: number | null): GulfCountry | null {
  if (lat == null || lng == null) return null;
  return GULF.find((c) => c.box(lat, lng)) ?? null;
}

/** أرقام الطوارئ مدموجة حسب الرقم (مثلاً البحرين: 999 للجميع) */
export function emergencyNumbers(c: GulfCountry | null): { label: string; number: string }[] {
  const list: [string, string][] = c
    ? [['🚑 الإسعاف', c.ambulance], ['🚓 الشرطة', c.police], ['☎️ الطوارئ الموحد', c.emergency]]
    : [['☎️ طوارئ دولي', '112']];
  const byNum = new Map<string, string>();
  for (const [label, num] of list) byNum.set(num, byNum.has(num) ? `${byNum.get(num)} / ${label}` : label);
  return [...byNum].map(([number, label]) => ({ label, number }));
}
