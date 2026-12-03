import '../calculator/profit_calculator.dart';
import '../models/expense.dart';
import '../models/product.dart';
import '../models/sale.dart';

enum ReportPeriod { daily, weekly, monthly }

/// نطاق تاريخي نصف مفتوح: [start, end).
class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool contains(DateTime d) {
    final x = DateTime(d.year, d.month, d.day);
    return !x.isBefore(start) && x.isBefore(end);
  }

  int get days => end.difference(start).inDays;

  /// نطاق الفترة الحالية التي تحتوي [ref].
  /// الأسبوع يبدأ يوم الأحد (المعتاد في السعودية).
  factory DateRange.forPeriod(ReportPeriod p, DateTime ref) {
    final d = DateTime(ref.year, ref.month, ref.day);
    switch (p) {
      case ReportPeriod.daily:
        return DateRange(d, _addDays(d, 1));
      case ReportPeriod.weekly:
        final fromSunday = d.weekday % 7; // الأحد=0
        final s = _addDays(d, -fromSunday);
        return DateRange(s, _addDays(s, 7));
      case ReportPeriod.monthly:
        return DateRange(
          DateTime(d.year, d.month, 1),
          DateTime(d.year, d.month + 1, 1),
        );
    }
  }

  DateRange previous(ReportPeriod p) {
    switch (p) {
      case ReportPeriod.daily:
      case ReportPeriod.weekly:
        return DateRange(_addDays(start, -days), start);
      case ReportPeriod.monthly:
        return DateRange(DateTime(start.year, start.month - 1, 1), start);
    }
  }

  /// آخر [n] يوماً حتى [ref] شاملاً.
  factory DateRange.lastDays(int n, DateTime ref) {
    final e = _addDays(DateTime(ref.year, ref.month, ref.day), 1);
    return DateRange(_addDays(e, -n), e);
  }
}

/// جمع الأيام بالتقويم (آمن مع التوقيت الصيفي بخلاف Duration).
DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

class ProductPerformance {
  const ProductPerformance({
    required this.productId,
    required this.name,
    required this.units,
    required this.revenue,
    required this.profit,
  });
  final String? productId;
  final String name;
  final int units;
  final double revenue;
  final double profit;
  double? get margin => revenue > 0 ? profit / revenue : null;
}

class DailyPoint {
  const DailyPoint(this.day, this.revenue, this.profit);
  final DateTime day;
  final double revenue;
  final double profit;
}

class PeriodSummary {
  const PeriodSummary({
    required this.range,
    required this.revenue,
    required this.productCosts,
    required this.expenses,
    required this.vatCollected,
    required this.orders,
    required this.units,
    required this.byProduct,
    required this.expensesByCategory,
    required this.daily,
  });

  final DateRange range;

  /// صافي المبيعات (بدون الضريبة).
  final double revenue;

  /// تكاليف المنتجات المباعة (شراء، شحن، عمولات، إعلان لكل طلب...).
  final double productCosts;

  /// المصروفات العامة المسجلة في الفترة.
  final double expenses;
  final double vatCollected;
  final int orders;
  final int units;
  final List<ProductPerformance> byProduct;
  final Map<ExpenseCategory, double> expensesByCategory;
  final List<DailyPoint> daily;

  double get totalCosts => productCosts + expenses;
  double get netProfit => revenue - totalCosts;
  double? get margin => revenue > 0 ? netProfit / revenue : null;
  double get grossProfit => revenue - productCosts;

  List<ProductPerformance> get topProducts {
    final l = byProduct.where((p) => p.profit > 0).toList()
      ..sort((a, b) => b.profit.compareTo(a.profit));
    return l;
  }

  /// الأقل ربحاً (تصاعدياً)، وتشمل الخاسرة.
  List<ProductPerformance> get leastProfitable {
    final l = [...byProduct]..sort((a, b) => a.profit.compareTo(b.profit));
    return l;
  }
}

class PeriodComparison {
  const PeriodComparison(this.current, this.previous);
  final PeriodSummary current;
  final PeriodSummary previous;

  /// نسبة التغير؛ null عند عدم وجود أساس للمقارنة.
  static double? change(double now, double before) {
    if (before.abs() < 0.005) return null;
    return (now - before) / before.abs();
  }

  double? get revenueChange => change(current.revenue, previous.revenue);
  double? get profitChange => change(current.netProfit, previous.netProfit);
  double? get expensesChange =>
      change(current.totalCosts, previous.totalCosts);
  double? get ordersChange =>
      change(current.orders.toDouble(), previous.orders.toDouble());
}

class StoreAnalytics {
  const StoreAnalytics._();

  static PeriodSummary summarize({
    required List<Sale> sales,
    required List<Expense> expenses,
    required DateRange range,
  }) {
    double revenue = 0, costs = 0, vat = 0, exp = 0;
    int units = 0;
    final inRange = sales.where((s) => range.contains(s.soldAt)).toList();
    final perProduct = <String, _Acc>{};
    final daily = <DateTime, _Acc>{};

    for (final s in inRange) {
      revenue += s.revenue;
      costs += s.cost;
      vat += s.vat;
      units += s.quantity;
      final key = s.productId ?? 'name:${s.productName}';
      perProduct.putIfAbsent(key, () => _Acc(s.productId, s.productName))
        ..units += s.quantity
        ..revenue += s.revenue
        ..profit += s.profit;
      final day = DateTime(s.soldAt.year, s.soldAt.month, s.soldAt.day);
      daily.putIfAbsent(day, () => _Acc(null, ''))
        ..revenue += s.revenue
        ..profit += s.profit;
    }

    final byCat = <ExpenseCategory, double>{};
    for (final e in expenses.where((e) => range.contains(e.spentAt))) {
      exp += e.amount;
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
      final day = DateTime(e.spentAt.year, e.spentAt.month, e.spentAt.day);
      daily.putIfAbsent(day, () => _Acc(null, '')).profit -= e.amount;
    }

    final points = <DailyPoint>[];
    for (var d = range.start; d.isBefore(range.end); d = _addDays(d, 1)) {
      final a = daily[d];
      points.add(DailyPoint(d, a?.revenue ?? 0, a?.profit ?? 0));
    }

    return PeriodSummary(
      range: range,
      revenue: revenue,
      productCosts: costs,
      expenses: exp,
      vatCollected: vat,
      orders: inRange.length,
      units: units,
      byProduct: perProduct.values
          .map(
            (a) => ProductPerformance(
              productId: a.id,
              name: a.name,
              units: a.units,
              revenue: a.revenue,
              profit: a.profit,
            ),
          )
          .toList(),
      expensesByCategory: byCat,
      daily: points,
    );
  }

  static PeriodComparison compare({
    required List<Sale> sales,
    required List<Expense> expenses,
    required ReportPeriod period,
    required DateTime ref,
  }) {
    final cur = DateRange.forPeriod(period, ref);
    return PeriodComparison(
      summarize(sales: sales, expenses: expenses, range: cur),
      summarize(sales: sales, expenses: expenses, range: cur.previous(period)),
    );
  }

  /// ترتيب منتجات الكتالوج حسب ربح الوحدة (للوحة التحكم والمقارنة).
  static List<(Product, ProfitResult)> rankCatalog(List<Product> products) {
    final l = products.map((p) => (p, p.result)).toList()
      ..sort((a, b) => b.$2.netProfit.compareTo(a.$2.netProfit));
    return l;
  }

  static List<(Product, ProfitResult)> losingProducts(List<Product> products) =>
      rankCatalog(products)
          .where((e) => e.$2.verdict == ProfitVerdict.loss)
          .toList()
          .reversed
          .toList();
}

class _Acc {
  _Acc(this.id, this.name);
  final String? id;
  final String name;
  int units = 0;
  double revenue = 0;
  double profit = 0;
}
