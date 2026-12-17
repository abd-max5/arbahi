import type { GulfCountry } from './gulf.ts';

export type Contact = { name: string; phone: string };

export type AlertInput = {
  name: string;
  age?: string;
  medical?: string;
  reason: string;
  bpm: number | null;
  pos: { lat: number; lng: number; acc?: number | null } | null;
  country: GulfCountry | null;
  familyLink?: string | null;
  at: Date;
};

export function mapsLink(lat: number, lng: number): string {
  return `https://maps.google.com/?q=${lat.toFixed(6)},${lng.toFixed(6)}`;
}

export function buildAlertMessage(a: AlertInput): string {
  const lines = [
    '🆘 تنبيه من رفيق السفر',
    `${a.name || 'المسافر'}${a.age ? ` (${a.age} سنة)` : ''} قد يحتاج مساعدة.`,
    `السبب: ${a.reason}`,
    a.bpm != null ? `النبض: ${a.bpm} نبضة/دقيقة` : 'النبض: لا توجد قراءة حديثة من السوارة',
    a.pos
      ? `الموقع: ${mapsLink(a.pos.lat, a.pos.lng)}${a.pos.acc ? ` (دقة ±${Math.round(a.pos.acc)}م)` : ''}`
      : 'الموقع: تعذّر تحديده',
  ];
  if (a.country) lines.push(`الدولة: ${a.country.name} — الإسعاف ${a.country.ambulance}، الشرطة ${a.country.police}`);
  if (a.medical) lines.push(`ملاحظات صحية: ${a.medical}`);
  if (a.familyLink) lines.push(`متابعة مباشرة: ${a.familyLink}`);
  lines.push(`الوقت: ${a.at.toLocaleString('ar-SA')}`);
  return lines.join('\n');
}

/** يوحّد رقم الجوال إلى صيغة دولية +XXXXXXXX، ويرجع null إذا غير صالح */
export function normalizePhone(input: string): string | null {
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  let s = input.replace(/[٠-٩]/g, (d) => String(arabicDigits.indexOf(d))).replace(/[^\d+]/g, '');
  if (s.startsWith('00')) s = '+' + s.slice(2);
  return /^\+\d{8,15}$/.test(s) ? s : null;
}

export function whatsappLink(phone: string, text: string): string {
  return `https://wa.me/${phone.replace('+', '')}?text=${encodeURIComponent(text)}`;
}
