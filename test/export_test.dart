import 'package:arbahi/core/l10n/strings.dart';
import 'package:arbahi/domain/analytics/store_analytics.dart';
import 'package:arbahi/domain/calculator/profit_calculator.dart';
import 'package:arbahi/domain/models/expense.dart';
import 'package:arbahi/domain/models/product.dart';
import 'package:arbahi/domain/models/sale.dart';
import 'package:arbahi/features/reports/report_export.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final product = Product(
    id: 'p1',
    name: 'عطر عود',
    input: const ProfitInput(sellingPrice: 115, productCost: 40, shippingCost: 20, vatRate: 0.15),
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
  final ref = DateTime(2026, 12, 3);
  final comparison = StoreAnalytics.compare(
    sales: [Sale.fromProduct(id: 's', product: product, quantity: 3, soldAt: ref)],
    expenses: [Expense(id: 'e', category: ExpenseCategory.marketing, amount: 50, spentAt: ref)],
    period: ReportPeriod.monthly,
    ref: ref,
  );

  for (final lang in ['ar', 'en']) {
    final labels = ReportLabels((k) => AppStrings.get(lang, k), isAr: lang == 'ar');

    test('تصدير PDF ($lang)', () async {
      final bytes = await ReportExporter.pdf(
        storeName: 'متجر عبق',
        periodTitle: 'ديسمبر 2026',
        comparison: comparison,
        products: [product],
        labels: labels,
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(5000));
    });

    test('تصدير Excel ($lang) وقراءة القيم', () {
      final bytes = ReportExporter.excel(comparison: comparison, products: [product], labels: labels);
      final x = Excel.decodeBytes(bytes);
      final summary = x.tables[labels.t('summary')]!;
      // الصف الثاني: المبيعات = 3 × 100
      expect(_num(summary.rows[1][1]!.value), 300);
      // صافي الربح = 3 × 40 − 50
      expect(_num(summary.rows[4][1]!.value), 70);
      expect(x.tables.keys, contains(labels.t('products')));
    });
  }
}

num _num(CellValue? v) => switch (v) {
      DoubleCellValue(:final value) => value,
      IntCellValue(:final value) => value,
      _ => double.nan,
    };
