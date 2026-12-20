import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/dashboard_stats.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'products_screen.dart';

class DashboardScreen extends StatelessWidget {
  final VoidCallback onAddProduct;
  const DashboardScreen({super.key, required this.onAddProduct});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final st = s.stats;
    final t = Theme.of(context);
    final store = s.profile?.storeName ?? '';

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: s.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(children: [
                const ArbahiLogo(size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('أهلاً${store.isEmpty ? '' : '، $store'}',
                            style: t.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        Text('اعرف ربحك الحقيقي',
                            style: t.textTheme.bodySmall?.copyWith(
                                color: t.colorScheme.onSurfaceVariant)),
                      ]),
                ),
              ]),
              const SizedBox(height: 16),
              SegmentedButton<StatsPeriod>(
                segments: [
                  for (final p in StatsPeriod.values)
                    ButtonSegment(value: p, label: Text(p.label)),
                ],
                selected: {s.period},
                showSelectedIcon: false,
                onSelectionChanged: (v) => s.setPeriod(v.first),
              ),
              const SizedBox(height: 16),
              _HeroProfit(st: st),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.8,
                children: [
                  StatCard(
                      label: 'إجمالي المبيعات',
                      value: sar(st.totalSales),
                      icon: Icons.point_of_sale_outlined),
                  StatCard(
                      label: 'إجمالي التكاليف',
                      value: sar(st.totalCosts),
                      icon: Icons.receipt_long_outlined),
                  StatCard(
                      label: 'إجمالي الطلبات',
                      value: count(st.totalOrders),
                      icon: Icons.shopping_bag_outlined),
                  StatCard(
                      label: 'عدد المنتجات',
                      value: count(st.productCount),
                      icon: Icons.inventory_2_outlined),
                ],
              ),
              if (st.totalOrders == 0 && s.products.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('لا توجد مبيعات في هذه الفترة'),
                      subtitle: const Text(
                          'سجّل مبيعاتك من صفحة المنتجات لتظهر الأرباح هنا.'),
                    ),
                  ),
                ),
              if (s.products.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: EmptyState(
                    icon: Icons.calculate_outlined,
                    title: 'ابدأ بإضافة منتجك الأول',
                    subtitle: 'أدخل السعر والتكاليف واعرف صافي ربحك فوراً.',
                    action: FilledButton(
                        onPressed: onAddProduct,
                        child: const Text('إضافة منتج')),
                  ),
                ),
              if (st.daily.length > 1) ...[
                const SectionTitle('المبيعات والأرباح'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
                    child: Column(children: [
                      SizedBox(height: 190, child: _Chart(points: st.daily)),
                      const SizedBox(height: 8),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        _legend(t.colorScheme.primary.withValues(alpha: 0.35), 'المبيعات'),
                        const SizedBox(width: 16),
                        _legend(ArbahiColors.profit, 'صافي الربح'),
                      ]),
                    ]),
                  ),
                ),
              ],
              if (st.topProducts.isNotEmpty) ...[
                const SectionTitle('الأكثر ربحية'),
                Card(
                  child: Column(children: [
                    for (final (i, p) in st.topProducts.indexed)
                      ListTile(
                        leading: CircleAvatar(
                            radius: 14,
                            backgroundColor:
                                ArbahiColors.profit.withValues(alpha: 0.12),
                            child: Text('${i + 1}',
                                style: const TextStyle(
                                    color: ArbahiColors.profit,
                                    fontWeight: FontWeight.w700))),
                        title: Text(p.name),
                        subtitle: Text('${count(p.unitsSold)} طلب · ${sar(p.revenue)}'),
                        trailing: ProfitChip(value: p.netProfit),
                      ),
                  ]),
                ),
              ],
              if (st.losingProducts.isNotEmpty) ...[
                SectionTitle('منتجات خاسرة',
                    trailing: Icon(Icons.warning_amber_rounded,
                        color: ArbahiColors.loss.withValues(alpha: 0.9))),
                Card(
                  child: Column(children: [
                    for (final p in st.losingProducts)
                      ListTile(
                        onTap: () => showProductSheet(context, p),
                        title: Text(p.name),
                        subtitle: Text(p.result.minimumSellingPrice == null
                            ? 'راجع العمولات'
                            : 'ارفع السعر إلى ${sar(p.result.minimumSellingPrice!)} على الأقل'),
                        trailing: ProfitChip(value: p.result.netProfit),
                      ),
                  ]),
                ),
              ],
              if (s.sales.isNotEmpty) ...[
                const SectionTitle('آخر المبيعات'),
                Card(
                  child: Column(children: [
                    for (final e in (s.sales.toList()
                          ..sort((a, b) => b.soldAt.compareTo(a.soldAt)))
                        .take(5))
                      ListTile(
                        dense: true,
                        title: Text('${e.productName} × ${e.quantity}'),
                        subtitle: Text(dayMonth(e.soldAt)),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          ProfitChip(value: e.netProfit),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => s.deleteSale(e.id),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _legend(Color c, String l) => Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(l, style: const TextStyle(fontSize: 12)),
      ]);
}

class _HeroProfit extends StatelessWidget {
  final DashboardStats st;
  const _HeroProfit({required this.st});
  @override
  Widget build(BuildContext context) {
    final neg = st.netProfit < 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: neg
              ? [const Color(0xFF991B1B), ArbahiColors.loss]
              : [ArbahiColors.green900, ArbahiColors.green800],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('صافي الأرباح', style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(sar(st.netProfit),
              style: const TextStyle(
                  color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20)),
          child: Text('هامش الربح ${pct(st.marginPercent)}',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

class _Chart extends StatelessWidget {
  final List<DailyPoint> points;
  const _Chart({required this.points});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final maxY = points
        .map((p) => p.sales)
        .fold<double>(0, (a, b) => a > b ? a : b);
    final minY = points
        .map((p) => p.profit)
        .fold<double>(0, (a, b) => a < b ? a : b);
    final step = (points.length / 4).ceil().clamp(1, 1000);
    final top = maxY <= 0 ? 10.0 : maxY * 1.15;
    final bottom = minY < 0 ? minY * 1.2 : 0.0;
    final yInterval = _niceStep((top - bottom) / 4);
    // الرسم الزمني يبقى من اليسار لليمين كما هو معتاد في الرسوم البيانية.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LineChart(LineChartData(
        minY: bottom,
        maxY: top,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) => FlLine(
              color: t.dividerColor.withValues(alpha: 0.3), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: yInterval,
              getTitlesWidget: (v, m) => (v / yInterval - (v / yInterval).round()).abs() > 1e-6
                  ? const SizedBox.shrink()
                  : Text(
                  v.abs() >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(0),
                  style: const TextStyle(fontSize: 10)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 24,
              getTitlesWidget: (v, m) {
                final i = v.toInt();
                if (i < 0 || i >= points.length || (points.length - 1 - i) % step != 0) {
                  return const SizedBox.shrink();
                }
                final d = points[i].day;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${d.day}/${d.month}', style: const TextStyle(fontSize: 10)),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(sarPlain(s.y),
                    TextStyle(color: s.bar.color, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (final (i, p) in points.indexed) FlSpot(i.toDouble(), p.sales)
            ],
            isCurved: false,
            color: t.colorScheme.primary.withValues(alpha: 0.35),
            barWidth: 2,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
                show: true,
                color: t.colorScheme.primary.withValues(alpha: 0.06)),
          ),
          LineChartBarData(
            spots: [
              for (final (i, p) in points.indexed) FlSpot(i.toDouble(), p.profit)
            ],
            isCurved: false,
            color: ArbahiColors.profit,
            barWidth: 3,
            dotData: const FlDotData(show: false),
          ),
        ],
      )),
    );
  }
}

double _niceStep(double raw) {
  if (raw <= 0) return 1;
  var mag = 1.0;
  while (mag * 10 <= raw) {
    mag *= 10;
  }
  while (mag > raw) {
    mag /= 10;
  }
  for (final m in [1, 2, 2.5, 5, 10]) {
    if (mag * m >= raw) return mag * m;
  }
  return mag * 10;
}
