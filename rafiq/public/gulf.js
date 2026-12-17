// دول الخليج وأرقام الطوارئ — التحديد بالموقع تقريبي (مربعات حدودية)
// الترتيب مهم: الدول الصغيرة أولاً حتى لا تبتلعها مربعات الدول الكبيرة.
const GULF = [
  { code: 'BH', name: 'البحرين', flag: '🇧🇭', dial: '+973', emergency: '999', ambulance: '999', police: '999',
    box: (la, ln) => la >= 25.55 && la <= 26.35 && ln >= 50.35 && ln <= 50.85 },
  { code: 'QA', name: 'قطر', flag: '🇶🇦', dial: '+974', emergency: '999', ambulance: '999', police: '999',
    box: (la, ln) => la >= 24.45 && la <= 26.2 && ln >= 50.7 && ln <= 51.7 },
  { code: 'KW', name: 'الكويت', flag: '🇰🇼', dial: '+965', emergency: '112', ambulance: '112', police: '112',
    box: (la, ln) => la >= 28.5 && la <= 30.1 && ln >= 46.5 && ln <= 48.5 },
  { code: 'AE', name: 'الإمارات', flag: '🇦🇪', dial: '+971', emergency: '999', ambulance: '998', police: '999',
    box: (la, ln) => la >= 22.6 && la <= 26.1 && ln >= 51.5 && ln <= 56.4 },
  { code: 'OM', name: 'عُمان', flag: '🇴🇲', dial: '+968', emergency: '9999', ambulance: '9999', police: '9999',
    box: (la, ln) => la >= 16.6 && la <= 26.4 && ln <= 59.9 && ln >= (la < 19.5 ? 52.0 : 55.4) },
  { code: 'SA', name: 'السعودية', flag: '🇸🇦', dial: '+966', emergency: '911', ambulance: '997', police: '999',
    box: (la, ln) => la >= 16.3 && la <= 32.2 && ln >= 34.5 && ln <= 55.7 },
];

function detectGulfCountry(lat, lng) {
  if (lat == null || lng == null) return null;
  return GULF.find((c) => c.box(lat, lng)) || null;
}

if (typeof module !== 'undefined') module.exports = { GULF, detectGulfCountry };
