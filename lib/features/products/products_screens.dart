import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../domain/calculator/profit_calculator.dart';
import '../../domain/models/plan.dart';
import '../../domain/models/product.dart';
import '../../state/providers.dart';
import '../calculator/calculator_screen.dart';
import '../common/widgets.dart';
import '../dashboard/dashboard_screen.dart';
import 'sale_sheet.dart';

enum ProductFilter { all, profitable, losing }

enum ProductSort { profit, margin, newest, name }

/// منطق التصفية والترتيب مفصول للاختبار.
List<Product> filterProducts(
  List<Product> products, {
  String query = '',
  ProductFilter filter = ProductFilter.all,
  ProductSort sort = ProductSort.profit,
}) {
  final q = query.trim().toLowerCase();
  final list = products.where((p) {
    if (q.isNotEmpty &&
        !p.name.toLowerCase().contains(q) &&
        !p.sku.toLowerCase().contains(q) &&
        !p.category.toLowerCase().contains(q)) {
      return false;
    }
    final v = p.result.verdict;
    return switch (filter) {
      ProductFilter.all => true,
      ProductFilter.profitable => v != ProfitVerdict.loss && v != ProfitVerdict.breakEven,
      ProductFilter.losing => v == ProfitVerdict.loss,
    };
  }).toList();
  switch (sort) {
    case ProductSort.profit:
      list.sort((a, b) => b.result.netProfit.compareTo(a.result.netProfit));
    case ProductSort.margin:
      list.sort((a, b) => (b.result.profitMargin ?? -99).compareTo(a.result.profitMargin ?? -99));
    case ProductSort.newest:
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    case ProductSort.name:
      list.sort((a, b) => a.name.compareTo(b.name));
  }
  return list;
}

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});
  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  String _query = '';
  ProductFilter _filter = ProductFilter.all;
  ProductSort _sort = ProductSort.profit;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final ent = ref.watch(entitlementsProvider);
    final items = filterProducts(data.products, query: _query, filter: _filter, sort: _sort);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('products')),
        actions: [
          IconButton(
            tooltip: context.tr('compare_products'),
            icon: const Icon(Icons.compare_arrows_rounded),
            onPressed: () => context.push('/compare'),
          ),
          PopupMenuButton<ProductSort>(
            tooltip: context.tr('sort'),
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => [
              for (final s in ProductSort.values)
                PopupMenuItem(value: s, child: Text(context.tr('sort_${s.name}'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/products/new'),
        icon: const Icon(Icons.add),
        label: Text(context.tr('add_product')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: context.tr('search_products'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in ProductFilter.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(context.tr('filter_${f.name}')),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          if (ent.maxProducts != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: (data.products.length / ent.maxProducts!).clamp(0, 1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(context.tr('products_used', {
                    'n': '${data.products.length}',
                    'max': '${ent.maxProducts}',
                  })),
                ],
              ),
            ),
          Expanded(
            child: data.products.isEmpty
                ? EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: context.tr('no_products_title'),
                    subtitle: context.tr('no_products_body'),
                    action: context.tr('add_first_product'),
                    onAction: () => context.push('/products/new'),
                  )
                : items.isEmpty
                    ? EmptyState(icon: Icons.search_off, title: context.tr('no_results'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => Card(
                          child: ProductTile(product: items[i], result: items[i].result),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(storeProvider).value;
    final product = data?.products.where((p) => p.id == productId).firstOrNull;
    if (product == null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.search_off, title: context.tr('not_found')));
    }
    final r = product.result;
    final sales = data!.sales.where((s) => s.productId == productId).toList();
    final unitsSold = sales.fold<int>(0, (s, x) => s + x.quantity);
    final totalProfit = sales.fold<double>(0, (s, x) => s + x.profit);

    return Scaffold(
      appBar: AppBar(
        title: Text(product.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: context.tr('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/products/$productId/edit'),
          ),
          IconButton(
            tooltip: context.tr('delete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: context.tr('delete_product'),
                message: context.tr('delete_product_body'),
                confirm: context.tr('delete'),
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              await ref.read(storeProvider.notifier).deleteProduct(productId);
              if (context.mounted) {
                context.pop();
                showSnack(context, context.tr('deleted'));
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showSaleSheet(context, product: product),
        icon: const Icon(Icons.point_of_sale_outlined),
        label: Text(context.tr('record_sale')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          Row(
            children: [
              Expanded(child: KpiCard(label: context.tr('units_sold'), value: Fmt.number(unitsSold))),
              const SizedBox(width: 10),
              Expanded(
                child: KpiCard(
                  label: context.tr('realized_profit'),
                  value: money(context, totalProfit),
                  valueColor: profitColor(totalProfit),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ProfitResultView(result: r),
          if (sales.isNotEmpty) ...[
            SectionHeader(context.tr('sales_history')),
            Card(
              child: Column(
                children: [
                  for (final s in sales.take(30))
                    ListTile(
                      dense: true,
                      title: Text('${s.quantity} × ${money(context, s.unitCustomerPays)}'),
                      subtitle: Text(Fmt.date(s.soldAt, context.langCode)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(money(context, s.profit),
                              style: TextStyle(color: profitColor(s.profit), fontWeight: FontWeight.w700)),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: context.tr('delete'),
                            onPressed: () async {
                              final ok = await confirmDialog(context,
                                  title: context.tr('delete_sale'),
                                  message: context.tr('delete_sale_body'),
                                  destructive: true,
                                  confirm: context.tr('delete'));
                              if (ok) await ref.read(storeProvider.notifier).deleteSale(s.id);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});
  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(storeProvider).value?.products ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('compare_products'))),
      body: PlanGate(
        feature: Feature.productComparison,
        child: products.length < 2
            ? EmptyState(icon: Icons.compare_arrows, title: context.tr('compare_need_two'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(context.tr('compare_pick')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in products)
                        FilterChip(
                          label: Text(p.name),
                          selected: _selected.contains(p.id),
                          onSelected: (v) => setState(() {
                            if (v && _selected.length < 4) {
                              _selected.add(p.id);
                            } else {
                              _selected.remove(p.id);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_selected.length >= 2) _table(context, products.where((p) => _selected.contains(p.id)).toList()),
                ],
              ),
      ),
    );
  }

  Widget _table(BuildContext context, List<Product> list) {
    final results = list.map((p) => p.result).toList();
    final bestProfit = results.map((r) => r.netProfit).reduce((a, b) => a > b ? a : b);
    final rows = <(String, String Function(ProfitResult), double Function(ProfitResult)?)>[
      (context.tr('selling_price'), (r) => money(context, r.input.sellingPrice), null),
      (context.tr('net_revenue'), (r) => money(context, r.netRevenue), null),
      (context.tr('total_cost'), (r) => money(context, r.totalCost), null),
      (context.tr('cost_shipping'), (r) => money(context, r.costs.shipping), null),
      (context.tr('fees_total'), (r) => money(context, r.costs.paymentGateway + r.costs.platformCommission), null),
      (context.tr('net_profit'), (r) => money(context, r.netProfit), (r) => r.netProfit),
      (context.tr('profit_margin'), (r) => Fmt.percent(r.profitMargin), (r) => r.netProfit),
      (context.tr('return_on_cost'), (r) => Fmt.percent(r.returnOnCost), null),
      (context.tr('min_selling_price'), (r) => r.minimumSellingPrice == null ? '—' : money(context, r.minimumSellingPrice!), null),
    ];
    return Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 20,
          columns: [
            DataColumn(label: Text(context.tr('metric'))),
            for (final p in list)
              DataColumn(label: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700))),
          ],
          rows: [
            for (final row in rows)
              DataRow(cells: [
                DataCell(Text(row.$1)),
                for (final r in results)
                  DataCell(Text(
                    row.$2(r),
                    style: TextStyle(
                      color: row.$3 == null ? null : profitColor(row.$3!(r)),
                      fontWeight: row.$3 != null && r.netProfit == bestProfit ? FontWeight.w800 : null,
                    ),
                  )),
              ]),
            DataRow(cells: [
              DataCell(Text(context.tr('verdict'))),
              for (final r in results) DataCell(VerdictBadge(r.verdict)),
            ]),
          ],
        ),
      ),
    );
  }
}
