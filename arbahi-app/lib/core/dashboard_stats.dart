import 'models.dart';
import 'profit_calculator.dart';

enum StatsPeriod { today, week, month, all }

extension StatsPeriodLabel on StatsPeriod {
  String get label => switch (this) {
        StatsPeriod.today => 'اليوم',
        StatsPeriod.week => '7 أيام',
        StatsPeriod.month => '30 يوماً',
        StatsPeriod.all => 'الكل',
      };

  /// بداية الفترة (شاملة). null تعني بلا حد.
  DateTime? start(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      StatsPeriod.today => today,
      StatsPeriod.week => today.subtract(const Duration(days: 6)),
      StatsPeriod.month => today.subtract(const Duration(days: 29)),
      StatsPeriod.all => null,
    };
  }
}

class ProductPerformance {
  final String name;
  final String? productId;
  final int unitsSold;
  final double revenue;
  final double netProfit;
  const ProductPerformance({
    required this.name,
    required this.productId,
    required this.unitsSold,
    required this.revenue,
    required this.netProfit,
  });
}

class DailyPoint {
  final DateTime day;
  final double sales;
  final double profit;
  const DailyPoint(this.day, this.sales, this.profit);
}

/// ملخص لوحة التحكم.
///
/// إجمالي المبيعات = مجموع (السعر الفعلي × الكمية) — ما دفعه العملاء.
/// إجمالي التكاليف = المبيعات − صافي الربح  (تشمل الضريبة المحصّلة للدولة).
/// هامش الربح = صافي الربح ÷ (المبيعات − الضريبة) × 100.
class DashboardStats {
  final double totalSales;
  final double totalTax;
  final double totalCosts;
  final double netProfit;
  final double marginPercent;
  final int productCount;
  final int totalOrders;
  final List<ProductPerformance> topProducts;

  /// منتجات صافي ربحها لكل طلب سالب (حسب تكاليفها الحالية).
  final List<Product> losingProducts;
  final List<DailyPoint> daily;

  const DashboardStats({
    required this.totalSales,
    required this.totalTax,
    required this.totalCosts,
    required this.netProfit,
    required this.marginPercent,
    required this.productCount,
    required this.totalOrders,
    required this.topProducts,
    required this.losingProducts,
    required this.daily,
  });

  static DashboardStats compute({
    required List<Product> products,
    required List<SaleEntry> sales,
    required StatsPeriod period,
    required DateTime now,
  }) {
    final start = period.start(now);
    final inPeriod =
        sales.where((s) => start == null || !s.soldAt.isBefore(start)).toList();

    double revenue = 0, tax = 0, profit = 0;
    int orders = 0;
    final byProduct = <String, ProductPerformance>{};
    final byDay = <DateTime, List<double>>{};

    for (final s in inPeriod) {
      revenue += s.revenue;
      tax += s.tax;
      profit += s.netProfit;
      orders += s.quantity;

      final key = s.productId ?? 'name:${s.productName}';
      final prev = byProduct[key];
      byProduct[key] = ProductPerformance(
        name: s.productName,
        productId: s.productId,
        unitsSold: (prev?.unitsSold ?? 0) + s.quantity,
        revenue: (prev?.revenue ?? 0) + s.revenue,
        netProfit: (prev?.netProfit ?? 0) + s.netProfit,
      );

      final d = DateTime(s.soldAt.year, s.soldAt.month, s.soldAt.day);
      final p = byDay.putIfAbsent(d, () => [0, 0]);
      p[0] += s.revenue;
      p[1] += s.netProfit;
    }

    // سلسلة يومية متصلة (تملأ الأيام الفارغة بصفر) للرسم البياني.
    final daily = <DailyPoint>[];
    if (byDay.isNotEmpty || start != null) {
      final today = DateTime(now.year, now.month, now.day);
      var first = start ??
          byDay.keys.reduce((a, b) => a.isBefore(b) ? a : b);
      // حد أقصى 90 يوماً في الرسم.
      final limit = today.subtract(const Duration(days: 89));
      if (first.isBefore(limit)) first = limit;
      for (var d = first;
          !d.isAfter(today);
          d = DateTime(d.year, d.month, d.day + 1)) {
        final v = byDay[d];
        daily.add(DailyPoint(d, ProfitCalculator.round2(v?[0] ?? 0),
            ProfitCalculator.round2(v?[1] ?? 0)));
      }
    }

    final top = byProduct.values.where((p) => p.netProfit > 0).toList()
      ..sort((a, b) => b.netProfit.compareTo(a.netProfit));

    final losing = products.where((p) => p.result.netProfit < 0).toList()
      ..sort((a, b) => a.result.netProfit.compareTo(b.result.netProfit));

    final netRevenue = revenue - tax;
    return DashboardStats(
      totalSales: ProfitCalculator.round2(revenue),
      totalTax: ProfitCalculator.round2(tax),
      totalCosts: ProfitCalculator.round2(revenue - profit),
      netProfit: ProfitCalculator.round2(profit),
      marginPercent: netRevenue > 0
          ? ProfitCalculator.round2(profit / netRevenue * 100)
          : 0,
      productCount: products.length,
      totalOrders: orders,
      topProducts: top.take(5).toList(),
      losingProducts: losing,
      daily: daily,
    );
  }
}
