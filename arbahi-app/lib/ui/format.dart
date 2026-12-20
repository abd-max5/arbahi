import 'package:intl/intl.dart';

final _money = NumberFormat('#,##0.00', 'en');
final _int = NumberFormat('#,##0', 'en');

// الأرقام تُعزل باتجاه LTR (LRI … PDI) حتى تظهر إشارة السالب والنسبة
// في مكانها الصحيح داخل النص العربي.
String _ltr(String s) => '\u2066$s\u2069';

/// 1,234.50 ر.س
String sar(num v) => '${_ltr(_money.format(v))} ر.س';
String sarPlain(num v) => _ltr(_money.format(v));
String pct(num v) => _ltr('${v.toStringAsFixed(1)}%');
String count(num v) => _int.format(v);

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];
String dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// يقبل الأرقام العربية الهندية والفاصلة العربية.
double? parseNum(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var t = s.trim();
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll(ar[i], '$i');
  }
  t = t.replaceAll('٫', '.').replaceAll('،', '').replaceAll(',', '');
  if (t.isEmpty) return 0;
  return double.tryParse(t);
}
