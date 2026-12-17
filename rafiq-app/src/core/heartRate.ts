// خدمة النبض القياسية في البلوتوث (Bluetooth SIG)
export const HEART_RATE_SERVICE = '0000180d-0000-1000-8000-00805f9b34fb';
export const HEART_RATE_MEASUREMENT = '00002a37-0000-1000-8000-00805f9b34fb';

/**
 * يقرأ قيمة النبض من خاصية Heart Rate Measurement.
 * البايت الأول أعلام: البت 0 = 1 يعني القيمة 16 بت، وإلا 8 بت.
 * يرجع null إذا كانت البيانات ناقصة أو القيمة صفر (السوارة ليست على اليد).
 */
export function parseHeartRate(bytes: Uint8Array): number | null {
  if (bytes.length < 2) return null;
  const sixteenBit = (bytes[0] & 0x01) === 1;
  if (sixteenBit && bytes.length < 3) return null;
  const bpm = sixteenBit ? bytes[1] | (bytes[2] << 8) : bytes[1];
  if (bpm <= 0 || bpm > 250) return null;
  return bpm;
}

/** حالة ملامسة الجلد (البت 1 و2): true ملامس، false غير ملامس، null غير مدعوم */
export function skinContact(bytes: Uint8Array): boolean | null {
  if (bytes.length < 1) return null;
  const supported = (bytes[0] & 0x04) !== 0;
  if (!supported) return null;
  return (bytes[0] & 0x02) !== 0;
}
