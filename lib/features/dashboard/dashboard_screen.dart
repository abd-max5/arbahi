import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../domain/analytics/store_analytics.dart';
import '../../domain/calculator/profit_calculator.dart';
import '../../domain/models/plan.dart';
import '../../domain/models/product.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';
import '../products/sale_sheet.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(storeProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final ent = ref.watch(entitlementsProvider);
    final now = DateTime.now();
    final month = StoreAnalytics.summarize(
      sales: data.sales,
      expenses: data.expenses,
      range: DateRange.forPeriod(ReportPeriod.monthly, now),
    );
    final last30 = StoreAnalytics.summarize(
      sales: data.sales,
      expenses: data.expenses,
      range: DateRange.lastDays(30, now),
    );
    final ranked = StoreAnalytics.rankCatalog(data.products);
    final losing = StoreAnalytics.losingProducts(data.products);
    final t = Theme.of(context);
    final greetingName = data.profile.fullName.split(' ').first;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(storeProvider.notifier).refresh(),
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: true,
              titleSpacing: 16,
              title: Row(
                children: [
                  const ArbahiLogo(size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('hello_name', {'name': greetingName}),
                          style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          data.profile.storeName,
                          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                if (ent.plan == Plan.free)
                  TextButton.icon(
                    onPressed: () => context.push('/subscription'),
                    icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                    label: Text(context.tr('upgrade')),
                  ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverList.list(
                children: [
                  _ProfitHero(summary: month),
                  const SizedBox(height: 12),
                  _QuickActions(hasProducts: data.products.isNotEmpty),
                  const SizedBox(height: 4),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.75,
                    padding: const EdgeInsets.only(top: 12),
                    children: [
                      KpiCard(
                        icon: Icons.payments_outlined,
                        label: context.tr('total_sales'),
                        value: money(context, month.revenue, compact: true),
                      ),
                      KpiCard(
                        icon: Icons.receipt_long_outlined,
                        label: context.tr('total_costs'),
                        value: money(context, month.totalCosts, compact: true),
                      ),
                      KpiCard(
                        icon: Icons.inventory_2_outlined,
                        label: context.tr('products_count'),
                        value: Fmt.number(data.products.length),
                      ),
                      KpiCard(
                        icon: Icons.shopping_bag_outlined,
                        label: context.tr('total_orders'),
                        value: Fmt.number(month.orders),
                      ),
                    ],
                  ),
                  SectionHeader(context.tr('sales_profit_chart')),
                  if (ent.has(Feature.advancedReports))
                    _TrendChart(summary: last30)
                  else
                    const UpgradeCard(feature: Feature.advancedReports, compact: true),
                  SectionHeader(
                    context.tr('top_products'),
                    action: data.products.isEmpty ? null : context.tr('view_all'),
                    onAction: () => context.go('/products'),
                  ),
                  if (data.products.isEmpty)
                    Card(
                      child: EmptyState(
                        icon: Icons.add_business_outlined,
                        title: context.tr('no_products_title'),
                        subtitle: context.tr('no_products_body'),
                        action: context.tr('add_first_product'),
                        onAction: () => context.push('/products/new'),
                      ),
                    )
                  else
                    _ProductList(
                      items: ranked.where((e) => e.$2.netProfit > 0).take(3).toList(),
                      emptyText: context.tr('no_profitable_products'),
                    ),
                  if (losing.isNotEmpty) ...[
                    SectionHeader(context.tr('losing_products')),
                    _ProductList(items: losing.take(3).toList(), emptyText: ''),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfitHero extends StatelessWidget {
  const _ProfitHero({required this.summary});
  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final profit = summary.netProfit;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryLight],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('net_profit_this_month'),
              style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              money(context, profit),
              style: TextStyle(
                color: profit < 0 ? const Color(0xFFFCA5A5) : Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeroStat(label: context.tr('profit_margin'), value: Fmt.percent(summary.margin)),
              const SizedBox(width: 24),
              _HeroStat(label: context.tr('units_sold'), value: Fmt.number(summary.units)),
              const SizedBox(width: 24),
              _HeroStat(label: context.tr('expenses'), value: money(context, summary.expenses, compact: true)),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12), overflow: TextOverflow.ellipsis),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.hasProducts});
  final bool hasProducts;

  @override
  Widget build(BuildContext context) {
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(
                  children: [
                    Icon(icon, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 6),
                    Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        );
    return Row(
      children: [
        action(Icons.add_box_outlined, context.tr('add_product'), () => context.push('/products/new')),
        const SizedBox(width: 10),
        action(Icons.point_of_sale_outlined, context.tr('record_sale'), () {
          if (!hasProducts) {
            showSnack(context, context.tr('add_product_first'));
            return;
          }
          showSaleSheet(context);
        }),
        const SizedBox(width: 10),
        action(Icons.receipt_outlined, context.tr('add_expense'), () => context.push('/expenses?add=1')),
      ],
    );
  }
}

class _ProductList extends StatelessWidget {
  const _ProductList({required this.items, required this.emptyText});
  final List<(Product, ProfitResult)> items;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Card(
        child: Padding(padding: const EdgeInsets.all(16), child: Text(emptyText)),
      );
    }
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            ProductTile(product: items[i].$1, result: items[i].$2),
          ],
        ],
      ),
    );
  }
}

class ProductTile extends StatelessWidget {
  const ProductTile({super.key, required this.product, required this.result, this.trailing});
  final Product product;
  final ProfitResult result;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = verdictColor(result.verdict);
    return ListTile(
      onTap: () => context.push('/products/${product.id}'),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(
          result.netProfit >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
          color: color,
        ),
      ),
      title: Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${context.tr('price')}: ${money(context, product.input.sellingPrice)}'),
      trailing: trailing ??
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(context, result.netProfit), style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              Text(Fmt.percent(result.profitMargin), style: TextStyle(color: color, fontSize: 12)),
            ],
          ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.summary});
  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final pts = summary.daily;
    final hasData = pts.any((p) => p.revenue != 0 || p.profit != 0);
    final t = Theme.of(context);
    if (!hasData) {
      return Card(
        child: SizedBox(
          height: 160,
          child: Center(child: Text(context.tr('no_sales_yet'), textAlign: TextAlign.center)),
        ),
      );
    }
    final maxY = pts.map((p) => math.max(p.revenue, p.profit)).reduce(math.max);
    final minY = math.min(0.0, pts.map((p) => p.profit).reduce(math.min));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
        child: Column(
          children: [
            Row(
              children: [
                _dot(t.colorScheme.primary), const SizedBox(width: 4), Text(context.tr('sales'), style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 16),
                _dot(AppColors.success), const SizedBox(width: 4), Text(context.tr('profit'), style: const TextStyle(fontSize: 12)),
                const Spacer(),
                Text(context.tr('last_30_days'), style: t.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: Directionality(
                // الرسوم الزمنية تُقرأ من اليسار لليمين حتى في العربية
                textDirection: TextDirection.ltr,
                child: LineChart(
                  LineChartData(
                    minY: minY * 1.1,
                    maxY: maxY <= 0 ? 1 : maxY * 1.15,
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (_) => FlLine(color: t.dividerColor, strokeWidth: 1),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 44,
                          minIncluded: false,
                          maxIncluded: false,
                          getTitlesWidget: (v, m) => Text(Fmt.number(v), style: const TextStyle(fontSize: 10)),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 7,
                          getTitlesWidget: (v, m) {
                            final i = v.toInt();
                            if (i < 0 || i >= pts.length || i % 7 != 0 || v != i) return const SizedBox.shrink();
                            return Text(Fmt.shortDate(pts[i].day, 'en'), style: const TextStyle(fontSize: 10));
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      _bar(pts.map((p) => p.revenue).toList(), t.colorScheme.primary),
                      _bar(pts.map((p) => p.profit).toList(), AppColors.success),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle));

  LineChartBarData _bar(List<double> ys, Color color) => LineChartBarData(
        spots: [for (var i = 0; i < ys.length; i++) FlSpot(i.toDouble(), ys[i])],
        isCurved: true,
        preventCurveOverShooting: true,
        color: color,
        barWidth: 2.5,
        dotData: const FlDotData(show: false),
        belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.08)),
      );
}
