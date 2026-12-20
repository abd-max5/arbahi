import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'calculator_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _q = '';
  ProductSort _sort = ProductSort.profitDesc;
  bool _losingOnly = false;
  final Set<String> _compare = {};

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list =
        s.filteredProducts(query: _q, sort: _sort, losingOnly: _losingOnly);
    _compare.removeWhere((id) => s.productById(id) == null);

    return Scaffold(
      appBar: AppBar(
        title: Text('المنتجات (${s.products.length})'),
        actions: [
          PopupMenuButton<ProductSort>(
            icon: const Icon(Icons.sort),
            tooltip: 'ترتيب',
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final v in ProductSort.values)
                PopupMenuItem(value: v, child: Text(v.label)),
            ],
          ),
        ],
      ),
      floatingActionButton: _compare.length >= 2
          ? FloatingActionButton.extended(
              onPressed: () => _showCompare(context,
                  _compare.map((id) => s.productById(id)!).toList()),
              icon: const Icon(Icons.compare_arrows),
              label: Text('مقارنة (${_compare.length})'),
            )
          : FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const CalculatorScreen())),
              icon: const Icon(Icons.add),
              label: const Text('منتج جديد'),
            ),
      body: s.products.isEmpty
          ? Center(
              child: EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'لا توجد منتجات بعد',
                subtitle: 'أضف أول منتج وتكاليفه لتعرف ربحك الحقيقي خلال دقيقة.',
                action: FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const CalculatorScreen())),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة منتج'),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              children: [
                TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: const InputDecoration(
                    hintText: 'ابحث بالاسم أو التصنيف',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  FilterChip(
                    label: Text(
                        'الخاسرة (${s.products.where((p) => p.result.netProfit < 0).length})'),
                    selected: _losingOnly,
                    selectedColor: ArbahiColors.loss.withValues(alpha: 0.15),
                    onSelected: (v) => setState(() => _losingOnly = v),
                  ),
                  Chip(label: Text(_sort.label)),
                  if (_compare.isNotEmpty)
                    ActionChip(
                      label: const Text('إلغاء التحديد'),
                      onPressed: () => setState(_compare.clear),
                    ),
                ]),
                if (_compare.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 6),
                    child: Text('اضغط مطولاً على منتجين أو أكثر للمقارنة',
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
                const SizedBox(height: 6),
                if (list.isEmpty)
                  const EmptyState(
                      icon: Icons.search_off,
                      title: 'لا نتائج',
                      subtitle: 'جرّب كلمة بحث أخرى أو أزل التصفية.'),
                for (final p in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ProductTile(
                      product: p,
                      selected: _compare.contains(p.id),
                      onTap: _compare.isNotEmpty
                          ? () => setState(() => _toggle(p.id))
                          : () => showProductSheet(context, p),
                      onLongPress: () => setState(() => _toggle(p.id)),
                    ),
                  ),
              ],
            ),
    );
  }

  void _toggle(String id) =>
      _compare.contains(id) ? _compare.remove(id) : _compare.add(id);
}

class _ProductTile extends StatelessWidget {
  final Product product;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _ProductTile(
      {required this.product,
      required this.selected,
      required this.onTap,
      required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final r = product.result;
    final t = Theme.of(context);
    return Card(
      shape: selected
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: t.colorScheme.primary, width: 2))
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(
              backgroundColor:
                  ArbahiColors.forValue(r.netProfit).withValues(alpha: 0.12),
              child: Icon(
                  selected
                      ? Icons.check
                      : (r.netProfit < 0
                          ? Icons.trending_down
                          : Icons.trending_up),
                  color: ArbahiColors.forValue(r.netProfit)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                        'السعر ${sar(product.costs.sellingPrice)}'
                        '${product.category != null ? ' · ${product.category}' : ''}',
                        style: t.textTheme.bodySmall?.copyWith(
                            color: t.colorScheme.onSurfaceVariant)),
                  ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              ProfitChip(value: r.netProfit),
              const SizedBox(height: 4),
              Text('هامش ${pct(r.marginPercent)}',
                  style: t.textTheme.bodySmall),
            ]),
          ]),
        ),
      ),
    );
  }
}

Future<void> showProductSheet(BuildContext context, Product p) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final r = p.result;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(p.name,
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                      child: StatCard(
                          label: 'صافي الربح',
                          value: sar(r.netProfit),
                          icon: Icons.payments_outlined,
                          valueColor: ArbahiColors.forValue(r.netProfit))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: StatCard(
                          label: 'هامش الربح',
                          value: pct(r.marginPercent),
                          icon: Icons.percent,
                          valueColor: ArbahiColors.forValue(r.netProfit))),
                ]),
                const SizedBox(height: 12),
                Text(r.recommendation),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    showRecordSaleDialog(context, p);
                  },
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('تسجيل مبيعات'),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => CalculatorScreen(product: p)));
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('تعديل'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: ArbahiColors.loss),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: ctx,
                          builder: (d) => AlertDialog(
                            title: const Text('حذف المنتج؟'),
                            content: Text(
                                'سيتم حذف "${p.name}". المبيعات المسجلة تبقى في التقارير.'),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(d, false),
                                  child: const Text('إلغاء')),
                              TextButton(
                                  onPressed: () => Navigator.pop(d, true),
                                  child: const Text('حذف',
                                      style: TextStyle(
                                          color: ArbahiColors.loss))),
                            ],
                          ),
                        );
                        if (ok == true && ctx.mounted) {
                          await ctx.read<AppState>().deleteProduct(p.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                        }
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('حذف'),
                    ),
                  ),
                ]),
              ]),
        ),
      );
    },
  );
}

Future<void> showRecordSaleDialog(BuildContext context, Product p) async {
  var qty = 1;
  var day = DateTime.now();
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('تسجيل مبيعات: ${p.name}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.filledTonal(
                onPressed: qty > 1 ? () => set(() => qty--) : null,
                icon: const Icon(Icons.remove)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('$qty',
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800)),
            ),
            IconButton.filledTonal(
                onPressed: () => set(() => qty++),
                icon: const Icon(Icons.add)),
          ]),
          const Text('عدد الطلبات'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(
                  context: ctx,
                  initialDate: day,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now());
              if (d != null) set(() => day = d);
            },
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(dayMonth(day)),
          ),
          const SizedBox(height: 12),
          Text('الربح المتوقع: ${sar(p.result.netProfit * qty)}',
              style: TextStyle(
                  color: ArbahiColors.forValue(p.result.netProfit),
                  fontWeight: FontWeight.w700)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (saved == true && context.mounted) {
    final now = DateTime.now();
    final at = DateTime(day.year, day.month, day.day, now.hour, now.minute);
    await context.read<AppState>().recordSale(p, qty, at);
    if (context.mounted) showSnack(context, 'تم تسجيل $qty طلب');
  }
}

void _showCompare(BuildContext context, List<Product> items) {
  final rows = <(String, String Function(Product))>[
    ('سعر البيع', (p) => sarPlain(p.costs.sellingPrice)),
    ('إجمالي التكلفة', (p) => sarPlain(p.result.totalCost)),
    ('صافي الربح', (p) => sarPlain(p.result.netProfit)),
    ('هامش الربح', (p) => pct(p.result.marginPercent)),
    ('العائد على التكلفة', (p) => pct(p.result.roiPercent)),
    ('الحد الأدنى للسعر', (p) => p.result.minimumSellingPrice == null
        ? '-' : sarPlain(p.result.minimumSellingPrice!)),
    ('الإعلان لكل طلب', (p) => sarPlain(p.costs.adCostPerOrder)),
    ('الشحن', (p) => sarPlain(p.costs.shippingCost)),
  ];
  final best = items.reduce(
      (a, b) => a.result.netProfit >= b.result.netProfit ? a : b);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('مقارنة المنتجات',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('الأعلى ربحاً لكل طلب: ${best.name}',
              style: const TextStyle(
                  color: ArbahiColors.profit, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 22,
              columns: [
                const DataColumn(label: Text('')),
                for (final p in items)
                  DataColumn(
                      label: Text(p.name,
                          style: const TextStyle(fontWeight: FontWeight.w700))),
              ],
              rows: [
                for (final (label, f) in rows)
                  DataRow(cells: [
                    DataCell(Text(label)),
                    for (final p in items)
                      DataCell(Text(f(p),
                          style: label == 'صافي الربح'
                              ? TextStyle(
                                  color:
                                      ArbahiColors.forValue(p.result.netProfit),
                                  fontWeight: FontWeight.w700)
                              : null)),
                  ]),
              ],
            ),
          ),
        ]),
      ),
    ),
  );
}
