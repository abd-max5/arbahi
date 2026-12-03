import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../domain/models/product.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

Future<void> showSaleSheet(BuildContext context, {Product? product}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _SaleSheet(initial: product),
  );
}

class _SaleSheet extends ConsumerStatefulWidget {
  const _SaleSheet({this.initial});
  final Product? initial;
  @override
  ConsumerState<_SaleSheet> createState() => _SaleSheetState();
}

class _SaleSheetState extends ConsumerState<_SaleSheet> {
  Product? _product;
  int _qty = 1;
  DateTime _date = DateTime.now();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _product = widget.initial ?? ref.read(storeProvider).value?.products.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(storeProvider).value?.products ?? const [];
    final p = _product;
    final r = p?.result;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('record_sale'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: p?.id,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('product')),
            items: [
              for (final x in products)
                DropdownMenuItem(value: x.id, child: Text(x.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (id) => setState(() => _product = products.firstWhere((x) => x.id == id)),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(context.tr('quantity'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton.filledTonal(
                onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 56,
                child: Text('$_qty', textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              IconButton.filledTonal(
                onPressed: () => setState(() => _qty++),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(context.tr('date')),
            trailing: Text(Fmt.date(_date, context.langCode)),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (d != null) setState(() => _date = d);
            },
          ),
          if (r != null) ...[
            const Divider(),
            Row(
              children: [
                Expanded(child: Text(context.tr('expected_profit'))),
                Text(
                  money(context, r.netProfit * _qty),
                  style: TextStyle(fontWeight: FontWeight.w800, color: profitColor(r.netProfit)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('sale_snapshot_note'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: p == null || _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await ref.read(storeProvider.notifier).recordSale(product: p, quantity: _qty, date: _date);
                      if (context.mounted) {
                        Navigator.pop(context);
                        showSnack(context, context.tr('sale_recorded'));
                      }
                    } catch (_) {
                      if (context.mounted) showSnack(context, context.tr('err_generic'), error: true);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(context.tr('save')),
          ),
        ],
      ),
    );
  }
}
