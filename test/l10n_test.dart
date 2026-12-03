import 'dart:io';

import 'package:arbahi/core/l10n/strings.dart';
import 'package:arbahi/data/assistant_service.dart';
import 'package:arbahi/data/auth_service.dart';
import 'package:arbahi/data/purchase_service.dart';
import 'package:arbahi/domain/assistant/insights_engine.dart';
import 'package:arbahi/domain/calculator/profit_calculator.dart';
import 'package:arbahi/domain/models/expense.dart';
import 'package:arbahi/domain/models/plan.dart';
import 'package:arbahi/domain/models/store_profile.dart';
import 'package:arbahi/domain/analytics/store_analytics.dart';
import 'package:arbahi/features/products/products_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

void main() {
  test('العربية والإنجليزية تحتويان نفس المفاتيح', () {
    final ar = AppStrings.ar.keys.toSet();
    final en = AppStrings.en.keys.toSet();
    expect(ar.difference(en), isEmpty, reason: 'missing in en');
    expect(en.difference(ar), isEmpty, reason: 'missing in ar');
  });

  test('كل المفاتيح الثابتة المستخدمة في الكود موجودة', () {
    final keys = <String>{};
    final call = RegExp(r"tr\(([^;]*?)\)", dotAll: true);
    final literal = RegExp(r"'([a-z][a-z0-9_]*)'");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final m in call.allMatches(src)) {
        for (final l in literal.allMatches(m.group(1)!)) {
          keys.add(l.group(1)!);
        }
      }
      // مفاتيح تمرر كقوائم ثابتة
      for (final m in RegExp(r"'((?:pf|ai_q|welcome_point)_[a-z0-9_]+)'").allMatches(src)) {
        keys.add(m.group(1)!);
      }
    }
    // استبعاد وسائط الاستبدال مثل {'name': ...}
    const argNames = {'name', 'plan', 'n', 'max', 'p', 'm', 'date', 'profit', 'margin', 'min', 'suggested', 'target', 'sales', 'orders', 'losing', 'share', 'loss', 'maxAd', 'increase', 'drop', 'category'};
    final missing = keys.where((k) => !argNames.contains(k) && !AppStrings.ar.containsKey(k)).toList();
    expect(missing, isEmpty);
    expect(keys.length, greaterThan(150));
  });

  test('المفاتيح الديناميكية (المبنية من enum) موجودة', () {
    final dynamicKeys = [
      for (final f in Feature.values) 'feature_${f.name}',
      for (final p in Plan.values) 'plan_${p.name}',
      for (final v in ProfitVerdict.values) 'rec_${v.name}',
      'verdict_excellent', 'verdict_good', 'verdict_weak', 'verdict_break_even', 'verdict_loss',
      for (final k in const ['productCost', 'shipping', 'packaging', 'paymentGateway', 'platformCommission', 'ads', 'returns']) 'cost_$k',
      for (final t in StoreType.values) 'store_type_${t.name}',
      for (final s in StoreSize.values) 'store_size_${s.name}',
      for (final c in AuthErrorCode.values) 'auth_err_${c.name}',
      for (final c in ExpenseCategory.values) 'exp_${c.name}',
      for (final f in ProductFilter.values) 'filter_${f.name}',
      for (final s in ProductSort.values) 'sort_${s.name}',
      for (final p in ReportPeriod.values) 'period_${p.name}',
      for (final m in ThemeMode.values) 'theme_${m.name}',
      for (final e in AssistantError.values) 'ai_err_${e.name}',
      for (final e in PurchaseError.values) 'purchase_err_${e.name}',
      for (final k in InsightKind.values) ...['ins_${k.name}_title', 'ins_${k.name}_body'],
    ];
    final missing = dynamicKeys.where((k) => !AppStrings.ar.containsKey(k) || !AppStrings.en.containsKey(k));
    expect(missing, isEmpty);
  });

  test('الاستبدال يعمل', () {
    expect(AppStrings.get('ar', 'units_per_month', {'n': '44'}), '44 وحدة شهرياً');
    expect(AppStrings.get('en', 'products_used', {'n': '2', 'max': '3'}), '2 of 3');
  });

  test('عناصر النصوص لا تترك أقواساً غير مستبدلة في الاستخدامات المعروفة', () {
    final s = AppStrings.get('ar', 'rec_loss', {'profit': '1', 'min': '2', 'suggested': '3'});
    expect(s.contains('{'), isFalse);
  });
}
