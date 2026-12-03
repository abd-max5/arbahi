import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../domain/analytics/store_analytics.dart';
import '../../domain/models/plan.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';
import 'report_export.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.monthly;
  DateTime _ref = DateTime.now();
  bool _exporting = false;

  void _shift(int dir) {
    setState(() {
      _ref = switch (_period) {
        ReportPeriod.daily => DateTime(_ref.year, _ref.month, _ref.day + dir),
        ReportPeriod.weekly => DateTime(_ref.year, _ref.month, _ref.day + 7 * dir),
        ReportPeriod.monthly => DateTime(_ref.year, _ref.month + dir, 1),
      };
    });
  }

  String _periodTitle(BuildContext context, DateRange r) {
    final lc = context.langCode;
    return switch (_period) {
      ReportPeriod.daily => Fmt.date(r.start, lc),
      ReportPeriod.weekly =>
        '${Fmt.date(r.start, lc)} – ${Fmt.date(r.end.subtract(const Duration(days: 1)), lc)}',
      ReportPeriod.monthly => Fmt.monthYear(r.start, lc),
    };
  }

  Future<void> _export(PeriodComparison c, String title, {required bool pdf}) async {
    final data = ref.read(storeProvider).value!;
    final labels = ReportLabels((k) => context.tr(k), isAr: context.isAr);
    setState(() => _exporting = true);
    try {
      final stamp = Fmt.fileStamp(c.current.range.start);
      if (pdf) {
        final bytes = await ReportExporter.pdf(
          storeName: data.profile.storeName,
          periodTitle: title,
          comparison: c,
          products: data.products,
          labels: labels,
        );
        await Printing.sharePdf(bytes: bytes, filename: 'arbahi-report-$stamp.pdf');
      } else {
        final bytes = ReportExporter.excel(comparison: c, products: data.products, labels: labels);
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                name: 'arbahi-report-$stamp.xlsx',
              ),
            ],
            fileNameOverrides: ['arbahi-report-$stamp.xlsx'],
          ),
        );
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('err_export'), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final ent = ref.watch(entitlementsProvider);
    final advanced = ent.has(Feature.advancedReports);
    final period = advanced ? _period : ReportPeriod.monthly;
    final c = StoreAnalytics.compare(sales: data.sales, expenses: data.expenses, period: period, ref: _ref);
    final cur = c.current;
    final title = _periodTitle(context, cur.range);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('reports')),
        actions: [
          if (_exporting)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            PopupMenuButton<String>(
              icon: const Icon(Icons.ios_share_rounded),
              tooltip: context.tr('export'),
              onSelected: (v) {
                if (!ent.has(Feature.exportReports)) {
                  showSnack(context, context.tr('available_in', {'plan': context.tr('plan_pro')}));
                  return;
                }
                _export(c, title, pdf: v == 'pdf');
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'pdf', child: ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(context.tr('export_pdf')))),
                PopupMenuItem(value: 'xlsx', child: ListTile(leading: const Icon(Icons.table_chart_outlined), title: Text(context.tr('export_excel')))),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SegmentedButton<ReportPeriod>(
            showSelectedIcon: false,
            segments: [
              for (final p in ReportPeriod.values)
                ButtonSegment(
                  value: p,
                  label: Text(context.tr('period_${p.name}')),
                  enabled: advanced || p == ReportPeriod.monthly,
                ),
            ],
            selected: {period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
              Expanded(child: Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
            ],
          ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: [
              KpiCard(label: context.tr('total_sales'), value: money(context, cur.revenue, compact: true), change: advanced ? c.revenueChange : null),
              KpiCard(
                label: context.tr('net_profit'),
                value: money(context, cur.netProfit, compact: true),
                valueColor: profitColor(cur.netProfit),
                change: advanced ? c.profitChange : null,
              ),
              KpiCard(label: context.tr('total_costs'), value: money(context, cur.totalCosts, compact: true), change: advanced ? c.expensesChange : null, invertChange: true),
              KpiCard(label: context.tr('total_orders'), value: Fmt.number(cur.orders), change: advanced ? c.ordersChange : null),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _row(context, context.tr('total_sales'), cur.revenue),
                  _row(context, context.tr('product_costs'), -cur.productCosts),
                  _row(context, context.tr('gross_profit'), cur.grossProfit, bold: true),
                  _row(context, context.tr('expenses'), -cur.expenses),
                  const Divider(height: 20),
                  _row(context, context.tr('net_profit'), cur.netProfit, bold: true, color: profitColor(cur.netProfit)),
                  _rowText(context, context.tr('profit_margin'), Fmt.percent(cur.margin)),
                  _row(context, context.tr('vat_collected'), cur.vatCollected),
                ],
              ),
            ),
          ),
          if (!advanced) ...[
            const SizedBox(height: 12),
            const UpgradeCard(feature: Feature.advancedReports, compact: true),
          ] else ...[
            if (period != ReportPeriod.daily) ...[
              SectionHeader(context.tr('daily_performance')),
              _DailyBars(summary: cur),
            ],
            SectionHeader(context.tr('best_products')),
            _perfList(context, cur.topProducts.take(5).toList()),
            SectionHeader(context.tr('least_profitable')),
            _perfList(context, cur.leastProfitable.take(5).toList()),
            if (cur.expensesByCategory.isNotEmpty) ...[
              SectionHeader(context.tr('expenses_by_category')),
              Card(
                child: Column(
                  children: [
                    for (final e in (cur.expensesByCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                      ListTile(dense: true, title: Text(context.tr('exp_${e.key.name}')), trailing: Text(money(context, e.value))),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _perfList(BuildContext context, List<ProductPerformance> list) {
    if (list.isEmpty) {
      return Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('no_sales_in_period'))));
    }
    return Card(
      child: Column(
        children: [
          for (final p in list)
            ListTile(
              dense: true,
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${p.units} ${context.tr('units')} · ${money(context, p.revenue)}'),
              trailing: Text(money(context, p.profit), style: TextStyle(color: profitColor(p.profit), fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, double v, {bool bold = false, Color? color}) =>
      _rowText(context, label, money(context, v), bold: bold, color: color);

  Widget _rowText(BuildContext context, String label, String v, {bool bold = false, Color? color}) {
    final s = TextStyle(fontWeight: bold ? FontWeight.w700 : null, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [Expanded(child: Text(label, style: s)), Text(v, style: s)]),
    );
  }
}

class _DailyBars extends StatelessWidget {
  const _DailyBars({required this.summary});
  final PeriodSummary summary;

  @override
  Widget build(BuildContext context) {
    final pts = summary.daily;
    if (pts.every((p) => p.revenue == 0 && p.profit == 0)) {
      return Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('no_sales_in_period'))));
    }
    final t = Theme.of(context);
    final maxY = pts.map((p) => math.max(p.revenue, p.profit)).reduce(math.max);
    final minY = math.min(0.0, pts.map((p) => p.profit).reduce(math.min));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
        child: SizedBox(
          height: 200,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: BarChart(
              BarChartData(
                maxY: maxY <= 0 ? 1 : maxY * 1.15,
                minY: minY * 1.15,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: t.dividerColor, strokeWidth: 1)),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: true, reservedSize: 44, minIncluded: false, maxIncluded: false, getTitlesWidget: (v, _) => Text(Fmt.number(v), style: const TextStyle(fontSize: 10))),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) {
                        final i = v.toInt();
                        final step = pts.length > 10 ? 5 : 1;
                        if (i % step != 0 || i >= pts.length || v != i) return const SizedBox.shrink();
                        return Text(Fmt.shortDate(pts[i].day, 'en'), style: const TextStyle(fontSize: 10));
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < pts.length; i++)
                    BarChartGroupData(x: i, barsSpace: 2, barRods: [
                      BarChartRodData(toY: pts[i].revenue, color: t.colorScheme.primary, width: pts.length > 10 ? 4 : 10, borderRadius: BorderRadius.circular(2)),
                      BarChartRodData(toY: pts[i].profit, color: profitColor(pts[i].profit), width: pts.length > 10 ? 4 : 10, borderRadius: BorderRadius.circular(2)),
                    ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
