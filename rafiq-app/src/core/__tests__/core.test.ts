/// <reference types="node" />
// تشغيل: npm test  (يستخدم مشغّل الاختبارات المدمج في Node)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { detectGulfCountry, emergencyNumbers } from '../gulf.ts';
import { parseHeartRate, skinContact } from '../heartRate.ts';
import { DEFAULT_MONITOR, initialMonitorState, onReading, checkSignal, snooze, recentBpm } from '../monitor.ts';
import { buildAlertMessage, normalizePhone, whatsappLink } from '../message.ts';

test('تحديد الدولة لمدن الخليج', () => {
  const cases: [number, number, string | undefined][] = [
    [24.71, 46.67, 'SA'], [21.54, 39.17, 'SA'], [26.43, 50.1, 'SA'],
    [25.2, 55.27, 'AE'], [24.45, 54.38, 'AE'], [25.29, 51.53, 'QA'],
    [26.23, 50.58, 'BH'], [29.37, 47.98, 'KW'], [23.59, 58.38, 'OM'],
    [17.02, 54.09, 'OM'], [30.04, 31.24, undefined],
  ];
  for (const [la, ln, code] of cases) assert.equal(detectGulfCountry(la, ln)?.code, code, `${la},${ln}`);
  assert.equal(detectGulfCountry(null, null), null);
});

test('أرقام الطوارئ تُدمج حسب الرقم', () => {
  assert.equal(emergencyNumbers(detectGulfCountry(26.23, 50.58)).length, 1); // البحرين 999
  assert.deepEqual(emergencyNumbers(detectGulfCountry(24.71, 46.67)).map((e) => e.number), ['997', '999', '911']);
  assert.deepEqual(emergencyNumbers(null).map((e) => e.number), ['112']);
});

test('قراءة قيمة النبض من البلوتوث', () => {
  assert.equal(parseHeartRate(new Uint8Array([0x00, 72])), 72);
  assert.equal(parseHeartRate(new Uint8Array([0x01, 0x2c, 0x01])), null); // 300 غير منطقي
  assert.equal(parseHeartRate(new Uint8Array([0x01, 95, 0])), 95);
  assert.equal(parseHeartRate(new Uint8Array([0x00, 0])), null);
  assert.equal(parseHeartRate(new Uint8Array([0x01, 95])), null);
  assert.equal(skinContact(new Uint8Array([0x06, 70])), true);
  assert.equal(skinContact(new Uint8Array([0x04, 70])), false);
  assert.equal(skinContact(new Uint8Array([0x00, 70])), null);
});

test('النبض المرتفع يحتاج 20 ثانية متواصلة قبل التنبيه', () => {
  const s = initialMonitorState();
  const cfg = DEFAULT_MONITOR;
  assert.equal(onReading(s, 150, 0, cfg, true), null);
  assert.equal(onReading(s, 155, 10_000, cfg, true), null);
  assert.equal(onReading(s, 80, 15_000, cfg, true), null); // عاد طبيعي: يبدأ العد من جديد
  assert.equal(onReading(s, 150, 16_000, cfg, true), null);
  assert.equal(onReading(s, 150, 30_000, cfg, true), null);
  const t = onReading(s, 152, 36_000, cfg, true);
  assert.equal(t?.kind, 'high');
  assert.match(t!.reason, /152/);
});

test('النبض المنخفض ينبّه، ولا تنبيه إذا الرحلة غير فعّالة', () => {
  const s = initialMonitorState();
  onReading(s, 40, 0, DEFAULT_MONITOR, false);
  assert.equal(onReading(s, 40, 25_000, DEFAULT_MONITOR, false), null);
  assert.equal(onReading(s, 40, 26_000, DEFAULT_MONITOR, true)?.kind, 'low');
});

test('«أنا بخير» يوقف التنبيه التلقائي 3 دقائق', () => {
  const s = initialMonitorState();
  onReading(s, 160, 0, DEFAULT_MONITOR, true);
  assert.ok(onReading(s, 160, 21_000, DEFAULT_MONITOR, true));
  snooze(s, 21_000, DEFAULT_MONITOR);
  onReading(s, 160, 22_000, DEFAULT_MONITOR, true);
  assert.equal(onReading(s, 160, 60_000, DEFAULT_MONITOR, true), null);
  assert.ok(onReading(s, 160, 21_000 + 180_001, DEFAULT_MONITOR, true));
});

test('انقطاع إشارة السوارة دقيقتين', () => {
  const s = initialMonitorState();
  assert.equal(checkSignal(s, 999_999, DEFAULT_MONITOR, true), null); // لم تتصل أبداً
  onReading(s, 75, 0, DEFAULT_MONITOR, true);
  assert.equal(checkSignal(s, 119_000, DEFAULT_MONITOR, true), null);
  assert.equal(checkSignal(s, 120_000, DEFAULT_MONITOR, true)?.kind, 'signal-lost');
  assert.equal(checkSignal(s, 120_000, DEFAULT_MONITOR, false), null);
  assert.equal(recentBpm(s, 20_000), 75);
  assert.equal(recentBpm(s, 40_000), null);
});

test('نص رسالة التنبيه', () => {
  const msg = buildAlertMessage({
    name: 'عبدالله', age: '40', medical: 'سكري', reason: 'طلب استغاثة (SOS)', bpm: 130,
    pos: { lat: 24.7136, lng: 46.6753, acc: 12 }, country: detectGulfCountry(24.7136, 46.6753),
    familyLink: 'https://example.com/family?trip=1&k=2', at: new Date(0),
  });
  assert.match(msg, /عبدالله \(40 سنة\)/);
  assert.match(msg, /maps\.google\.com\/\?q=24\.713600,46\.675300/);
  assert.match(msg, /الإسعاف 997/);
  assert.match(msg, /سكري/);
  assert.match(msg, /متابعة مباشرة/);
  const noPos = buildAlertMessage({ name: '', reason: 'x', bpm: null, pos: null, country: null, at: new Date(0) });
  assert.match(noPos, /تعذّر تحديده/);
  assert.match(noPos, /لا توجد قراءة/);
});

test('توحيد أرقام الجوال', () => {
  assert.equal(normalizePhone('+966 51 234 5678'), '+966512345678');
  assert.equal(normalizePhone('00971501234567'), '+971501234567');
  assert.equal(normalizePhone('+٩٦٦٥١٢٣٤٥٦٧٨'), '+966512345678');
  assert.equal(normalizePhone('0512345678'), null);
  assert.equal(whatsappLink('+966512345678', 'مرحبا'), 'https://wa.me/966512345678?text=%D9%85%D8%B1%D8%AD%D8%A8%D8%A7');
});
