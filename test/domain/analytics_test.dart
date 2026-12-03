import 'package:arbahi/domain/analytics/store_analytics.dart';
import 'package:arbahi/domain/assistant/insights_engine.dart';
import 'package:arbahi/domain/calculator/profit_calculator.dart';
import 'package:arbahi/domain/models/expense.dart';
import 'package:arbahi/domain/models/plan.dart';
import 'package:arbahi/domain/models/product.dart';
import 'package:arbahi/domain/models/sale.dart';
import 'package:arbahi/domain/models/store_profile.dart';
import 'package:flutter_test/flutter_test.dart';

Product _p(String id, ProfitInput input) => Product(
      id: id,
      name: id,
      input: input,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  final good = _p(
    'good',
    const ProfitInput(sellingPrice: 100, productCost: 40, shippingCost: 10),
  ); // ربح 50
  final losing = _p(
    'losing',
    const ProfitInput(sellingPrice: 50, productCost: 45, shippingCost: 15),
  ); // خسارة 10

  group('DateRange', () {
    test('الأسبوع يبدأ الأحد', () {
      // 2026-12-03 يوم خميس
      final r = DateRange.forPeriod(ReportPeriod.weekly, DateTime(2026, 12, 3));
      expect(r.start, DateTime(2026, 11, 29));
      expect(r.end, DateTime(2026, 12, 6));
      expect(r.start.weekday, DateTime.sunday);
    });

    test('الأحد نفسه يبدأ أسبوعه', () {
      final r = DateRange.forPeriod(ReportPeriod.weekly, DateTime(2026, 11, 29, 23));
      expect(r.start, DateTime(2026, 11, 29));
    });

    test('الشهر السابق ليناير هو ديسمبر من السنة السابقة', () {
      final r = DateRange.forPeriod(ReportPeriod.monthly, DateTime(2026, 1, 15));
      final prev = r.previous(ReportPeriod.monthly);
      expect(prev.start, DateTime(2025, 12, 1));
      expect(prev.end, DateTime(2026, 1, 1));
      expect(r.days, 31);
    });

    test('اليوم والسابق', () {
      final r = DateRange.forPeriod(ReportPeriod.daily, DateTime(2026, 3, 1, 15));
      expect(r.contains(DateTime(2026, 3, 1, 23, 59)), isTrue);
      expect(r.contains(DateTime(2026, 3, 2)), isFalse);
      expect(r.previous(ReportPeriod.daily).start, DateTime(2026, 2, 28));
    });
  });

  group('ملخص الفترة', () {
    final sales = [
      Sale.fromProduct(id: '1', product: good, quantity: 3, soldAt: DateTime(2026, 12, 1)),
      Sale.fromProduct(id: '2', product: losing, quantity: 2, soldAt: DateTime(2026, 12, 2)),
      Sale.fromProduct(id: '3', product: good, quantity: 1, soldAt: DateTime(2026, 11, 15)),
    ];
    final expenses = [
      Expense(id: 'e1', category: ExpenseCategory.marketing, amount: 30, spentAt: DateTime(2026, 12, 2)),
      Expense(id: 'e2', category: ExpenseCategory.storage, amount: 20, spentAt: DateTime(2026, 12, 3)),
      Expense(id: 'e3', category: ExpenseCategory.storage, amount: 99, spentAt: DateTime(2026, 11, 3)),
    ];

    final s = StoreAnalytics.summarize(
      sales: sales,
      expenses: expenses,
      range: DateRange.forPeriod(ReportPeriod.monthly, DateTime(2026, 12, 3)),
    );

    test('المبيعات والتكاليف والربح', () {
      expect(s.revenue, closeTo(300 + 100, 1e-9));
      expect(s.productCosts, closeTo(150 + 120, 1e-9));
      expect(s.expenses, 50);
      expect(s.totalCosts, closeTo(320, 1e-9));
      expect(s.netProfit, closeTo(80, 1e-9));
      expect(s.margin, closeTo(0.2, 1e-9));
      expect(s.orders, 2);
      expect(s.units, 5);
    });

    test('المنتجات الأفضل والأقل ربحاً', () {
      expect(s.topProducts.map((p) => p.name), ['good']);
      expect(s.topProducts.first.profit, closeTo(150, 1e-9));
      expect(s.leastProfitable.first.name, 'losing');
      expect(s.leastProfitable.first.profit, closeTo(-20, 1e-9));
    });

    test('المصروفات حسب الفئة', () {
      expect(s.expensesByCategory[ExpenseCategory.marketing], 30);
      expect(s.expensesByCategory[ExpenseCategory.storage], 20);
    });

    test('السلسلة اليومية تغطي كل أيام الشهر ومجموعها = صافي الربح', () {
      expect(s.daily.length, 31);
      final sum = s.daily.fold<double>(0, (a, d) => a + d.profit);
      expect(sum, closeTo(s.netProfit, 1e-9));
    });

    test('المقارنة مع الشهر السابق', () {
      final c = StoreAnalytics.compare(
        sales: sales,
        expenses: expenses,
        period: ReportPeriod.monthly,
        ref: DateTime(2026, 12, 3),
      );
      expect(c.previous.revenue, 100);
      expect(c.previous.netProfit, closeTo(50 - 99, 1e-9));
      expect(c.revenueChange, closeTo(3.0, 1e-9));
      expect(PeriodComparison.change(10, 0), isNull);
    });

    test('تعديل المنتج لاحقاً لا يغير المبيعات المسجلة', () {
      final edited = good.copyWith(
        input: good.input.copyWith(productCost: 90),
      );
      expect(edited.result.netProfit, closeTo(0, 1e-9));
      expect(sales.first.profit, closeTo(150, 1e-9));
    });
  });

  group('ترتيب الكتالوج', () {
    test('الخاسرة والأكثر ربحاً', () {
      final ranked = StoreAnalytics.rankCatalog([losing, good]);
      expect(ranked.first.$1.id, 'good');
      expect(StoreAnalytics.losingProducts([losing, good]).single.$1.id, 'losing');
    });
  });

  group('محرك التوصيات', () {
    test('يكتشف المنتج الخاسر ويقترح سعراً', () {
      final insights = InsightsEngine.analyze(products: [good, losing]);
      final l = insights.firstWhere((i) => i.kind == InsightKind.losingProduct);
      expect(l.product!.id, 'losing');
      expect(l.severity, InsightSeverity.critical);
      expect(l.values['minPrice'], closeTo(60, 1e-9));
      expect(insights.first.severity, InsightSeverity.critical);
    });

    test('ينبه على الشحن المرتفع', () {
      final heavy = _p(
        'heavy',
        const ProfitInput(sellingPrice: 100, productCost: 20, shippingCost: 30),
      );
      final insights = InsightsEngine.analyze(products: [heavy]);
      expect(insights.any((i) => i.kind == InsightKind.highShipping), isTrue);
    });

    test('حساسية الشحن', () {
      final s = InsightsEngine.shippingSensitivity([good], 0.2)!;
      expect(s.profitBefore, closeTo(50, 1e-9));
      expect(s.profitAfter, closeTo(48, 1e-9));
      expect(s.profitDropPercent, closeTo(0.04, 1e-9));
    });

    test('متجر صحي', () {
      final insights = InsightsEngine.analyze(products: [good]);
      expect(insights.first.kind, InsightKind.healthy);
    });

    test('سياق الذكاء الاصطناعي لا يحتوي بيانات شخصية', () {
      final ctx = InsightsEngine.buildAiContext(
        products: [good],
        month: StoreAnalytics.summarize(
          sales: const [],
          expenses: const [],
          range: DateRange.lastDays(30, DateTime(2026, 12, 3)),
        ),
        storeType: 'fashion',
      );
      expect(ctx.keys, isNot(contains('email')));
      expect((ctx['products'] as List).single['net_profit'], 50);
    });
  });

  group('الباقات', () {
    test('المجانية: 3 منتجات فقط وبدون مساعد', () {
      final e = Entitlements.of(Plan.free);
      expect(e.canAddProduct(2), isTrue);
      expect(e.canAddProduct(3), isFalse);
      expect(e.has(Feature.aiAssistant), isFalse);
      expect(e.has(Feature.productComparison), isFalse);
    });

    test('الاحترافية: غير محدود + مقارنة + مصروفات، بدون مساعد', () {
      final e = Entitlements.of(Plan.pro);
      expect(e.canAddProduct(1000), isTrue);
      expect(e.has(Feature.productComparison), isTrue);
      expect(e.has(Feature.expenseAnalysis), isTrue);
      expect(e.has(Feature.aiAssistant), isFalse);
    });

    test('الأعمال: كل المزايا', () {
      final e = Entitlements.of(Plan.business);
      for (final f in Feature.values) {
        expect(e.has(f), isTrue, reason: f.name);
      }
      expect(Entitlements.requiredPlanFor(Feature.aiAssistant), Plan.business);
      expect(Entitlements.requiredPlanFor(Feature.exportReports), Plan.pro);
    });

    test('انتهاء الاشتراك يعيد المستخدم للمجانية', () {
      final p = StoreProfile(
        userId: 'u',
        plan: Plan.pro,
        planExpiresAt: DateTime(2026, 1, 1),
      );
      expect(p.effectivePlan(DateTime(2026, 2, 1)), Plan.free);
      expect(p.effectivePlan(DateTime(2025, 12, 1)), Plan.pro);
    });
  });

  group('التسلسل JSON', () {
    test('المنتج ذهاباً وإياباً', () {
      final p = _p(
        'x',
        const ProfitInput(
          sellingPrice: 115,
          productCost: 40,
          vatRate: 0.15,
          discountType: DiscountType.percent,
          discountValue: 0.1,
          returnRate: 0.05,
          costPerReturn: 20,
        ),
      );
      final back = Product.fromJson(p.toJson());
      expect(back.result.netProfit, closeTo(p.result.netProfit, 1e-9));
      expect(back.input.discountType, DiscountType.percent);
    });

    test('أرقام Supabase النصية (numeric) تُقرأ بشكل صحيح', () {
      final j = _p('y', const ProfitInput(sellingPrice: 10)).toJson()
        ..['selling_price'] = '99.50';
      expect(Product.fromJson(j).input.sellingPrice, 99.5);
    });

    test('البيع والمصروف', () {
      final s = Sale.fromProduct(id: 's', product: good, quantity: 2, soldAt: DateTime(2026, 5, 9));
      expect(Sale.fromJson(s.toJson()).profit, closeTo(100, 1e-9));
      expect(s.toJson()['sold_at'], '2026-05-09');
      final e = Expense(id: 'e', category: ExpenseCategory.salaries, amount: 10, spentAt: DateTime(2026, 5, 9));
      expect(Expense.fromJson(e.toJson()).category, ExpenseCategory.salaries);
    });
  });
}
