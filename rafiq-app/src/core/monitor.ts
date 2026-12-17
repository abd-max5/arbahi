// قواعد المراقبة — منطق خالص بدون أي اعتماد على الجوال (قابل للاختبار)
export type MonitorConfig = {
  high: number;              // تنبيه إذا زاد النبض عن
  low: number;               // تنبيه إذا قل عن
  abnormalSeconds: number;   // مدة الاستمرار قبل التنبيه
  signalLossSeconds: number; // انقطاع القراءات أثناء الرحلة
  cooldownMs: number;        // بعد «أنا بخير» لا نعيد التنبيه التلقائي فوراً
};

export const DEFAULT_MONITOR: MonitorConfig = {
  high: 140,
  low: 45,
  abnormalSeconds: 20,
  signalLossSeconds: 120,
  cooldownMs: 3 * 60 * 1000,
};

export type Trigger = { kind: 'high' | 'low' | 'signal-lost'; reason: string };

export type MonitorState = {
  lastBpm: number | null;
  lastReadingAt: number | null; // null = لم تصل أي قراءة
  abnormalSince: number | null;
  cooldownUntil: number;
};

export function initialMonitorState(): MonitorState {
  return { lastBpm: null, lastReadingAt: null, abnormalSince: null, cooldownUntil: 0 };
}

export function isAbnormal(bpm: number, cfg: MonitorConfig): boolean {
  return bpm > cfg.high || bpm < cfg.low;
}

/**
 * قراءة نبض جديدة. يرجع Trigger إذا استمر النبض غير الطبيعي المدة المحددة
 * و`armed` صحيحة (الرحلة فعّالة ولا يوجد تنبيه جارٍ).
 */
export function onReading(s: MonitorState, bpm: number, now: number, cfg: MonitorConfig, armed: boolean): Trigger | null {
  s.lastBpm = bpm;
  s.lastReadingAt = now;
  if (!isAbnormal(bpm, cfg)) {
    s.abnormalSince = null;
    return null;
  }
  if (s.abnormalSince == null) s.abnormalSince = now;
  if (!armed || now < s.cooldownUntil) return null;
  if (now - s.abnormalSince < cfg.abnormalSeconds * 1000) return null;
  const high = bpm > cfg.high;
  return {
    kind: high ? 'high' : 'low',
    reason: `نبض ${high ? 'مرتفع' : 'منخفض'} (${bpm} نبضة/دقيقة) لأكثر من ${cfg.abnormalSeconds} ثانية`,
  };
}

/** فحص دوري لانقطاع القراءات من السوارة */
export function checkSignal(s: MonitorState, now: number, cfg: MonitorConfig, armed: boolean): Trigger | null {
  if (!armed || s.lastReadingAt == null || now < s.cooldownUntil) return null;
  const silent = now - s.lastReadingAt;
  if (silent < cfg.signalLossSeconds * 1000) return null;
  return {
    kind: 'signal-lost',
    reason: `انقطعت قراءة النبض من السوارة منذ ${Math.max(1, Math.round(silent / 60000))} دقيقة`,
  };
}

/** المستخدم ضغط «أنا بخير» */
export function snooze(s: MonitorState, now: number, cfg: MonitorConfig): void {
  s.abnormalSince = null;
  s.cooldownUntil = now + cfg.cooldownMs;
}

/** هل القراءة الأخيرة حديثة بما يكفي لعرضها/إرسالها */
export function recentBpm(s: MonitorState, now: number, maxAgeMs = 30000): number | null {
  return s.lastBpm != null && s.lastReadingAt != null && now - s.lastReadingAt <= maxAgeMs ? s.lastBpm : null;
}
