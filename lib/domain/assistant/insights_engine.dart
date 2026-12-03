import '../analytics/store_analytics.dart';
import '../calculator/profit_calculator.dart';
import '../models/expense.dart';
import '../models/product.dart';

enum InsightKind {
  losingProduct,
  weakMargin,
  highShipping,
  highAds,
  highReturns,
  highExpenses,
  shippingSensitivity,
  healthy,
}

enum InsightSeverity { critical, warning, info, positive }

/// ملاحظة تحليلية قابلة للترجمة: المفتاح [kind] + بيانات رقمية،
/// وتتولى الواجهة صياغة النص باللغة المختارة.
class Insight {
  const Insight({
    required this.kind,
    required this.severity,
    this.product,
    this.values = const {},
  });

  final InsightKind kind;
  final InsightSeverity severity;
  final Product? product;
  final Map<String, double> values;
}

/// المحرك القاعدي للمساعد: يعمل محلياً دون إنترنت ولكل الباقات
/// كطبقة أولى، ويُرسَل ملخصه إلى نموذج الذكاء الاصطناعي في باقة الأعمال.
class InsightsEngine {
  const InsightsEngine._();

  static const double weakMarginThreshold = ProfitCalculator.goodMargin;
  static const double shippingShareThreshold = 0.25;
  static const double adsShareThreshold = 0.5;
  static const double returnsShareThreshold = 0.08;
  static const double expensesShareThreshold = 0.30;

  static List<Insight> analyze({
    required List<Product> products,
    PeriodSummary? period,
  }) {
    final out = <Insight>[];

    for (final p in products) {
      final r = p.result;
      final rev = r.netRevenue;
      if (r.verdict == ProfitVerdict.loss) {
        out.add(
          Insight(
            kind: InsightKind.losingProduct,
            severity: InsightSeverity.critical,
            product: p,
            values: {
              'loss': -r.netProfit,
              'minPrice': r.minimumSellingPrice ?? double.nan,
              'suggestedPrice': r.suggestedPrice ?? double.nan,
            },
          ),
        );
      } else if (r.verdict == ProfitVerdict.weak ||
          r.verdict == ProfitVerdict.breakEven) {
        out.add(
          Insight(
            kind: InsightKind.weakMargin,
            severity: InsightSeverity.warning,
            product: p,
            values: {
              'margin': r.profitMargin ?? 0,
              'suggestedPrice': r.suggestedPrice ?? double.nan,
              'targetMargin': p.input.targetMargin,
            },
          ),
        );
      }

      if (rev > 0 && r.costs.shipping / rev > shippingShareThreshold) {
        out.add(
          Insight(
            kind: InsightKind.highShipping,
            severity: InsightSeverity.warning,
            product: p,
            values: {'share': r.costs.shipping / rev},
          ),
        );
      }

      final profitBeforeAds = r.netProfit + r.costs.ads;
      if (r.costs.ads > 0 &&
          profitBeforeAds > 0 &&
          r.costs.ads / profitBeforeAds > adsShareThreshold) {
        out.add(
          Insight(
            kind: InsightKind.highAds,
            severity: InsightSeverity.warning,
            product: p,
            values: {
              'share': r.costs.ads / profitBeforeAds,
              'maxAd': r.maxAdCostPerOrder,
            },
          ),
        );
      }

      if (rev > 0 && r.costs.returns / rev > returnsShareThreshold) {
        out.add(
          Insight(
            kind: InsightKind.highReturns,
            severity: InsightSeverity.warning,
            product: p,
            values: {'share': r.costs.returns / rev},
          ),
        );
      }
    }

    if (period != null && period.revenue > 0) {
      final share = period.expenses / period.revenue;
      if (share > expensesShareThreshold) {
        final top = _topCategory(period.expensesByCategory);
        out.add(
          Insight(
            kind: InsightKind.highExpenses,
            severity: InsightSeverity.warning,
            values: {
              'share': share,
              'topCategory': top == null ? -1 : top.index.toDouble(),
            },
          ),
        );
      }
    }

    final sens = shippingSensitivity(products, 0.20);
    if (sens != null && sens.profitDropPercent > 0) {
      out.add(
        Insight(
          kind: InsightKind.shippingSensitivity,
          severity: InsightSeverity.info,
          values: {
            'increase': 0.20,
            'drop': sens.profitDropPercent,
            'turnLosing': sens.productsTurningLosing.toDouble(),
          },
        ),
      );
    }

    out.sort((a, b) => a.severity.index.compareTo(b.severity.index));
    if (out.every((i) => i.severity == InsightSeverity.info) &&
        products.isNotEmpty) {
      out.insert(
        0,
        const Insight(
          kind: InsightKind.healthy,
          severity: InsightSeverity.positive,
        ),
      );
    }
    return out;
  }

  /// أثر ارتفاع الشحن بنسبة [increase] على مجموع ربح الوحدات في الكتالوج.
  static ShippingSensitivity? shippingSensitivity(
    List<Product> products,
    double increase,
  ) {
    if (products.isEmpty) return null;
    double before = 0, after = 0;
    var turning = 0;
    for (final p in products) {
      final r0 = p.result;
      final r1 = ProfitCalculator.withShippingChange(p.input, increase);
      before += r0.netProfit;
      after += r1.netProfit;
      if (r0.netProfit > ProfitCalculator.epsilon &&
          r1.netProfit < -ProfitCalculator.epsilon) {
        turning++;
      }
    }
    final drop = before > 0 ? (before - after) / before : 0.0;
    return ShippingSensitivity(
      profitBefore: before,
      profitAfter: after,
      profitDropPercent: drop,
      productsTurningLosing: turning,
    );
  }

  static ExpenseCategory? _topCategory(Map<ExpenseCategory, double> m) {
    if (m.isEmpty) return null;
    return m.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  /// ملخص منظم يُرسل لنموذج الذكاء الاصطناعي (بدون أي بيانات شخصية).
  static Map<String, dynamic> buildAiContext({
    required List<Product> products,
    required PeriodSummary month,
    required String storeType,
  }) {
    double r2(double v) => roundMoney(v);
    return {
      'currency': 'SAR',
      'store_type': storeType,
      'month': {
        'net_sales_ex_vat': r2(month.revenue),
        'product_costs': r2(month.productCosts),
        'general_expenses': r2(month.expenses),
        'net_profit': r2(month.netProfit),
        'margin': month.margin == null ? null : r2(month.margin! * 100),
        'orders': month.orders,
        'expenses_by_category': {
          for (final e in month.expensesByCategory.entries)
            e.key.name: r2(e.value),
        },
      },
      'products': [
        for (final p in products.take(50))
          () {
            final r = p.result;
            return {
              'name': p.name,
              'selling_price': r2(p.input.sellingPrice),
              'net_revenue': r2(r.netRevenue),
              'costs': {
                for (final e in r.costs.toMap().entries) e.key: r2(e.value),
              },
              'net_profit': r2(r.netProfit),
              'margin_pct':
                  r.profitMargin == null ? null : r2(r.profitMargin! * 100),
              'min_price': r.minimumSellingPrice == null
                  ? null
                  : r2(r.minimumSellingPrice!),
              'units_sold_this_month': month.byProduct
                  .where((b) => b.productId == p.id)
                  .fold<int>(0, (s, b) => s + b.units),
            };
          }(),
      ],
    };
  }
}

class ShippingSensitivity {
  const ShippingSensitivity({
    required this.profitBefore,
    required this.profitAfter,
    required this.profitDropPercent,
    required this.productsTurningLosing,
  });
  final double profitBefore;
  final double profitAfter;
  final double profitDropPercent;
  final int productsTurningLosing;
}
