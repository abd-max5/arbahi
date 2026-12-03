import 'package:intl/intl.dart';

/// تنسيق المبالغ بالريال السعودي بأرقام لاتينية (المعتاد في التطبيقات المالية السعودية).
class Fmt {
  const Fmt._();

  static final _money = NumberFormat('#,##0.00', 'en');
  static final _compact = NumberFormat('#,##0', 'en');
  static final _pct = NumberFormat('0.0', 'en');

  /// محارف عزل الاتجاه (LRI/PDI) تضمن ظهور الإشارة السالبة يسار الرقم داخل النص العربي.
  static const _lri = '\u2066';
  static const _pdi = '\u2069';

  static String money(double v, {bool ar = true, bool compact = false, bool isolate = true}) {
    if (v.isNaN || v.isInfinite) return '—';
    final n = compact && v.abs() >= 10000 ? _compact.format(v) : _money.format(v);
    final num = isolate ? '$_lri$n$_pdi' : n;
    return ar ? '$num ر.س' : 'SAR $num';
  }

  static String number(num v) => _compact.format(v);

  static String percent(double? ratio, {bool isolate = true}) {
    if (ratio == null || ratio.isNaN || ratio.isInfinite) return '—';
    final s = '${_pct.format(ratio * 100)}%';
    return isolate ? '$_lri$s$_pdi' : s;
  }

  static String signedPercent(double? ratio) {
    if (ratio == null) return '—';
    final s = percent(ratio, isolate: false);
    return ratio > 0 ? '+$s' : s;
  }

  static String date(DateTime d, String locale) =>
      DateFormat('d MMM yyyy', locale).format(d);

  static String monthYear(DateTime d, String locale) =>
      DateFormat('MMMM yyyy', locale).format(d);

  static String fileStamp(DateTime d) => DateFormat('yyyy-MM-dd', 'en').format(d);

  static String shortDate(DateTime d, String locale) =>
      DateFormat('d/M', 'en').format(d);
}

/// يحوّل الأرقام العربية-الهندية والفواصل العربية إلى صيغة قابلة للتحليل.
/// "١٢٫٥" → 12.5 ، "1,234.5" → 1234.5 ، "12,5" → 12.5
double? parseLocalizedNumber(String raw) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in raw.trim().split('')) {
    final i = arabic.indexOf(ch);
    final j = persian.indexOf(ch);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (ch == '٫') {
      b.write('.');
    } else if (ch == '٬' || ch == ' ' || ch == '%' || ch == '‏') {
      // فاصل آلاف عربي أو رموز: تجاهل
    } else {
      b.write(ch);
    }
  }
  var s = b.toString();
  if (s.isEmpty) return null;
  if (s.contains(',') && s.contains('.')) {
    s = s.replaceAll(',', '');
  } else {
    s = s.replaceAll(',', '.');
  }
  final v = double.tryParse(s);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return v;
}
