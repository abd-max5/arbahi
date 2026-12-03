import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/repository.dart';
import '../../domain/calculator/profit_calculator.dart';
import '../../domain/models/product.dart';
import '../../domain/models/store_profile.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

/// الحاسبة الذكية. ثلاثة أوضاع:
///  * حاسبة حرة (تبويب الحاسبة) مع زر "حفظ كمنتج".
///  * إضافة منتج جديد.
///  * تعديل منتج ([productId]).
class CalculatorScreen extends ConsumerStatefulWidget {
  const CalculatorScreen({super.key, this.productId, this.asNewProduct = false});
  final String? productId;
  final bool asNewProduct;

  @override
  ConsumerState<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends ConsumerState<CalculatorScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _cost = TextEditingController();
  final _shipping = TextEditingController();
  final _packaging = TextEditingController();
  final _gwPct = TextEditingController();
  final _gwFixed = TextEditingController();
  final _platform = TextEditingController();
  final _ads = TextEditingController();
  final _discount = TextEditingController();
  final _returnRate = TextEditingController();
  final _returnCost = TextEditingController();
  final _fixedMonthly = TextEditingController();
  final _target = TextEditingController(text: '20');

  bool _vatOn = true;
  bool _includesVat = true;
  DiscountType _discountType = DiscountType.none;
  bool _busy = false;
  Product? _editing;

  bool get _isEdit => widget.productId != null;

  List<TextEditingController> get _all => [
        _name, _price, _cost, _shipping, _packaging, _gwPct, _gwFixed,
        _platform, _ads, _discount, _returnRate, _returnCost, _fixedMonthly,
        _target,
      ];

  @override
  void initState() {
    super.initState();
    final data = ref.read(storeProvider).value;
    if (data == null) return;
    if (_isEdit) {
      _editing = data.products.where((p) => p.id == widget.productId).firstOrNull;
      if (_editing != null) _loadInput(_editing!.name, _editing!.input);
    } else {
      _loadDefaults(data.profile);
    }
    final monthlyExpenses = _avgMonthlyExpenses();
    if (monthlyExpenses > 0 && _fixedMonthly.text.isEmpty) {
      _fixedMonthly.text = _f(monthlyExpenses);
    }
  }

  double _avgMonthlyExpenses() {
    final data = ref.read(storeProvider).value;
    if (data == null) return 0;
    final since = DateTime.now().subtract(const Duration(days: 90));
    final total = data.expenses
        .where((e) => e.spentAt.isAfter(since))
        .fold<double>(0, (s, e) => s + e.amount);
    return roundMoney(total / 3);
  }

  static String _f(double v) {
    if (v == 0) return '';
    return v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : roundMoney(v).toString();
  }

  void _loadDefaults(StoreProfile p) {
    _vatOn = p.vatRegistered;
    _includesVat = true;
    _gwPct.text = _f(p.defaultGatewayPercent * 100);
    _gwFixed.text = _f(p.defaultGatewayFixed);
    _platform.text = _f(p.defaultPlatformPercent * 100);
    _shipping.text = _f(p.defaultShipping);
    _packaging.text = _f(p.defaultPackaging);
  }

  void _loadInput(String name, ProfitInput i) {
    _name.text = name;
    _price.text = _f(i.sellingPrice);
    _cost.text = _f(i.productCost);
    _shipping.text = _f(i.shippingCost);
    _packaging.text = _f(i.packagingCost);
    _gwPct.text = _f(i.paymentGatewayPercent * 100);
    _gwFixed.text = _f(i.paymentGatewayFixed);
    _platform.text = _f(i.platformCommissionPercent * 100);
    _ads.text = _f(i.adCostPerOrder);
    _vatOn = i.vatRate > 0;
    _includesVat = i.priceIncludesVat;
    _discountType = i.discountType;
    _discount.text = _f(
      i.discountType == DiscountType.percent ? i.discountValue * 100 : i.discountValue,
    );
    _returnRate.text = _f(i.returnRate * 100);
    _returnCost.text = _f(i.costPerReturn);
    _target.text = _f(i.targetMargin * 100);
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  double _n(TextEditingController c) => parseLocalizedNumber(c.text) ?? 0;

  /// يبني المدخلات من الحقول؛ null إن كان السعر غير مُدخل بعد.
  ProfitInput? get _input {
    final price = parseLocalizedNumber(_price.text);
    if (price == null || price <= 0) return null;
    return ProfitInput(
      productName: _name.text.trim(),
      sellingPrice: price,
      productCost: _n(_cost),
      shippingCost: _n(_shipping),
      packagingCost: _n(_packaging),
      paymentGatewayPercent: _n(_gwPct) / 100,
      paymentGatewayFixed: _n(_gwFixed),
      platformCommissionPercent: _n(_platform) / 100,
      adCostPerOrder: _n(_ads),
      vatRate: _vatOn ? 0.15 : 0,
      priceIncludesVat: _includesVat,
      discountType: _discountType,
      discountValue: _discountType == DiscountType.percent
          ? _n(_discount) / 100
          : (_discountType == DiscountType.fixed ? _n(_discount) : 0),
      returnRate: _n(_returnRate) / 100,
      costPerReturn: _n(_returnCost),
      monthlyFixedCosts: _n(_fixedMonthly),
      targetMargin: _n(_target) / 100,
    );
  }

  ProfitResult? get _result {
    final i = _input;
    if (i == null || i.validate().isNotEmpty) return null;
    return ProfitCalculator.calculate(i);
  }

  String? _pct(String? v) {
    final x = parseLocalizedNumber(v ?? '') ?? 0;
    return (x < 0 || x >= 100) ? context.tr('err_percent') : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final input = _input;
    if (input == null || input.validate().isNotEmpty) {
      showSnack(context, context.tr('err_check_inputs'), error: true);
      return;
    }
    if (_name.text.trim().isEmpty) {
      showSnack(context, context.tr('err_product_name'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final saved = await ref.read(storeProvider.notifier).saveProduct(
            id: _editing?.id,
            name: _name.text,
            input: input,
            sku: _editing?.sku ?? '',
            category: _editing?.category ?? '',
            notes: _editing?.notes ?? '',
          );
      if (!mounted) return;
      showSnack(context, context.tr('product_saved'));
      if (_isEdit || widget.asNewProduct) {
        context.pop();
      } else {
        // من الحاسبة الحرة: انتقل لصفحة المنتج وأفرغ الحاسبة
        setState(() {
          _name.clear();
          _price.clear();
          _cost.clear();
          _ads.clear();
          _discount.clear();
          _discountType = DiscountType.none;
        });
        context.push('/products/${saved.id}');
      }
    } on PlanLimitException {
      if (!mounted) return;
      final go = await confirmDialog(
        context,
        title: context.tr('limit_reached_title'),
        message: context.tr('limit_reached_body'),
        confirm: context.tr('upgrade_now'),
      );
      if (go && mounted) context.push('/subscription');
    } catch (_) {
      if (mounted) showSnack(context, context.tr('err_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final title = _isEdit
        ? context.tr('edit_product')
        : (widget.asNewProduct ? context.tr('add_product') : context.tr('profit_calculator'));
    final sar = context.tr('sar');

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (!_isEdit)
            IconButton(
              tooltip: context.tr('reset'),
              icon: const Icon(Icons.restart_alt_rounded),
              onPressed: () {
                final p = ref.read(storeProvider).value?.profile;
                setState(() {
                  for (final c in _all) {
                    c.clear();
                  }
                  _target.text = '20';
                  _discountType = DiscountType.none;
                  if (p != null) _loadDefaults(p);
                });
              },
            ),
        ],
      ),
      body: Form(
        key: _form,
        onChanged: () => setState(() {}),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
          children: [
            _Group(
              title: context.tr('essentials'),
              icon: Icons.sell_outlined,
              initiallyExpanded: true,
              collapsible: false,
              children: [
                TextFormField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: context.tr('product_name')),
                ),
                _row(
                  NumberField(
                    controller: _price,
                    label: context.tr('selling_price'),
                    suffix: sar,
                    autofocus: !_isEdit && widget.asNewProduct,
                  ),
                  NumberField(
                    controller: _cost,
                    label: context.tr('product_cost'),
                    suffix: sar,
                  ),
                ),
                _row(
                  NumberField(controller: _shipping, label: context.tr('shipping_cost'), suffix: sar),
                  NumberField(controller: _packaging, label: context.tr('packaging_cost'), suffix: sar),
                ),
              ],
            ),
            _Group(
              title: context.tr('fees_and_ads'),
              icon: Icons.account_balance_wallet_outlined,
              children: [
                _row(
                  NumberField(controller: _gwPct, label: context.tr('gateway_percent'), suffix: '%', validator: _pct),
                  NumberField(controller: _gwFixed, label: context.tr('gateway_fixed'), suffix: sar),
                ),
                _row(
                  NumberField(controller: _platform, label: context.tr('platform_percent'), suffix: '%', validator: _pct),
                  NumberField(controller: _ads, label: context.tr('ad_cost_per_order'), suffix: sar),
                ),
              ],
            ),
            _Group(
              title: context.tr('tax_and_discounts'),
              icon: Icons.percent_rounded,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _vatOn,
                  onChanged: (v) => setState(() => _vatOn = v),
                  title: Text(context.tr('apply_vat')),
                ),
                if (_vatOn)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _includesVat,
                    onChanged: (v) => setState(() => _includesVat = v),
                    title: Text(context.tr('price_includes_vat')),
                  ),
                SegmentedButton<DiscountType>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: DiscountType.none, label: Text(context.tr('no_discount'))),
                    ButtonSegment(value: DiscountType.percent, label: Text(context.tr('discount_percent'))),
                    ButtonSegment(value: DiscountType.fixed, label: Text(context.tr('discount_fixed'))),
                  ],
                  selected: {_discountType},
                  onSelectionChanged: (s) => setState(() => _discountType = s.first),
                ),
                if (_discountType != DiscountType.none)
                  NumberField(
                    controller: _discount,
                    label: context.tr('discount_value'),
                    suffix: _discountType == DiscountType.percent ? '%' : sar,
                    validator: _discountType == DiscountType.percent ? _pct : null,
                  ),
              ],
            ),
            _Group(
              title: context.tr('returns_and_targets'),
              icon: Icons.assignment_return_outlined,
              children: [
                _row(
                  NumberField(controller: _returnRate, label: context.tr('return_rate'), suffix: '%', validator: _pct),
                  NumberField(controller: _returnCost, label: context.tr('cost_per_return'), suffix: sar),
                ),
                Text(
                  context.tr('cost_per_return_hint'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                _row(
                  NumberField(
                    controller: _fixedMonthly,
                    label: context.tr('monthly_fixed_costs'),
                    suffix: sar,
                  ),
                  NumberField(
                    controller: _target,
                    label: context.tr('target_margin'),
                    suffix: '%',
                    validator: _pct,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (result == null)
              _HintCard(text: context.tr(_input == null ? 'enter_price_hint' : 'err_check_inputs'))
            else
              ProfitResultView(result: result),
          ],
        ),
      ),
      bottomNavigationBar: _BottomBar(
        result: result,
        busy: _busy,
        label: context.tr(_isEdit ? 'save_changes' : 'save_as_product'),
        onSave: _save,
      ),
    );
  }

  Widget _row(Widget a, Widget b) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      );
}

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.icon,
    required this.children,
    this.initiallyExpanded = false,
    this.collapsible = true,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool initiallyExpanded;
  final bool collapsible;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          for (final c in children) ...[c, const SizedBox(height: 12)],
        ],
      ),
    );
    final header = Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700))),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: collapsible
            ? Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  title: header,
                  initiallyExpanded: initiallyExpanded,
                  maintainState: true,
                  childrenPadding: EdgeInsets.zero,
                  children: [body],
                ),
              )
            : Column(
                children: [
                  Padding(padding: const EdgeInsets.all(16), child: header),
                  body,
                ],
              ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.result,
    required this.busy,
    required this.label,
    required this.onSave,
  });
  final ProfitResult? result;
  final bool busy;
  final String label;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = result;
    return Material(
      color: t.colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('net_profit'), style: t.textTheme.bodySmall),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        r == null ? '—' : money(context, r.netProfit),
                        style: t.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: r == null ? null : profitColor(r.netProfit),
                        ),
                      ),
                    ),
                    if (r != null)
                      Text(
                        '${context.tr('margin')}: ${Fmt.percent(r.profitMargin)}',
                        style: t.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 170,
                child: FilledButton(
                  onPressed: busy || r == null ? null : onSave,
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// عرض كامل لنتيجة الحساب: المؤشرات، التوصية، وتفصيل التكاليف.
class ProfitResultView extends StatelessWidget {
  const ProfitResultView({super.key, required this.result});
  final ProfitResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final t = Theme.of(context);
    final cards = <(String, String, Color?)>[
      (context.tr('total_cost'), money(context, r.totalCost), null),
      (context.tr('net_profit'), money(context, r.netProfit), profitColor(r.netProfit)),
      (context.tr('profit_margin'), Fmt.percent(r.profitMargin), profitColor(r.netProfit)),
      (context.tr('return_on_cost'), Fmt.percent(r.returnOnCost), profitColor(r.netProfit)),
      (
        context.tr('min_selling_price'),
        r.minimumSellingPrice == null ? context.tr('not_achievable') : money(context, r.minimumSellingPrice!),
        null,
      ),
      (
        context.tr('break_even'),
        r.input.monthlyFixedCosts <= 0
            ? context.tr('no_fixed_costs')
            : (r.breakEvenUnits == null
                ? context.tr('never')
                : context.tr('units_per_month', {'n': Fmt.number(r.breakEvenUnits!)})),
        null,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Recommendation(result: r),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: [
            for (final c in cards) KpiCard(label: c.$1, value: c.$2, valueColor: c.$3),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.tr('price_breakdown'),
                    style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                _line(context, context.tr('selling_price'), r.input.sellingPrice),
                if (r.discountAmount > 0) _line(context, context.tr('discount'), -r.discountAmount),
                _line(context, context.tr('customer_pays'), r.customerPays, bold: true),
                if (r.vatAmount > 0) _line(context, context.tr('vat'), -r.vatAmount),
                _line(context, context.tr('net_revenue'), r.netRevenue, bold: true),
                const Divider(height: 20),
                Text(context.tr('cost_breakdown'),
                    style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                CostBreakdownBar(result: r),
                const SizedBox(height: 10),
                for (final e in r.costs.toMap().entries)
                  if (e.value > 0) _line(context, context.tr('cost_${e.key}'), e.value),
                const Divider(height: 20),
                _line(context, context.tr('total_cost'), r.totalCost, bold: true),
                _line(context, context.tr('net_profit'), r.netProfit,
                    bold: true, color: profitColor(r.netProfit)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _line(
                  context,
                  context.tr('suggested_price_for', {'m': Fmt.percent(r.input.targetMargin)}),
                  r.suggestedPrice ?? double.nan,
                  bold: true,
                ),
                _line(context, context.tr('max_ad_cost'), r.maxAdCostPerOrder),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _line(BuildContext context, String label, double v, {bool bold = false, Color? color}) {
    final style = TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(v.isNaN ? context.tr('not_achievable') : money(context, v), style: style),
        ],
      ),
    );
  }
}

const costColors = <String, Color>{
  'productCost': Color(0xFF0B4D33),
  'shipping': Color(0xFF2563EB),
  'packaging': Color(0xFF7C3AED),
  'paymentGateway': Color(0xFFD97706),
  'platformCommission': Color(0xFFDB2777),
  'ads': Color(0xFF0891B2),
  'returns': Color(0xFF64748B),
};

class CostBreakdownBar extends StatelessWidget {
  const CostBreakdownBar({super.key, required this.result});
  final ProfitResult result;

  @override
  Widget build(BuildContext context) {
    final entries = result.costs.toMap().entries.where((e) => e.value > 0).toList();
    final profit = result.netProfit > 0 ? result.netProfit : 0.0;
    final total = entries.fold<double>(0, (s, e) => s + e.value) + profit;
    if (total <= 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 14,
            child: Row(
              children: [
                for (final e in entries)
                  Expanded(
                    flex: (e.value / total * 1000).round().clamp(1, 1000),
                    child: Container(color: costColors[e.key]),
                  ),
                if (profit > 0)
                  Expanded(
                    flex: (profit / total * 1000).round().clamp(1, 1000),
                    child: Container(color: AppColors.success.withValues(alpha: 0.5)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final e in entries)
              _Legend(color: costColors[e.key]!, label: context.tr('cost_${e.key}')),
            if (profit > 0)
              _Legend(color: AppColors.success.withValues(alpha: 0.5), label: context.tr('net_profit')),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11)),
        ],
      );
}

class _Recommendation extends StatelessWidget {
  const _Recommendation({required this.result});
  final ProfitResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final (color, icon) = switch (r.verdict) {
      ProfitVerdict.excellent || ProfitVerdict.good => (AppColors.success, Icons.trending_up_rounded),
      ProfitVerdict.weak || ProfitVerdict.breakEven => (AppColors.warning, Icons.trending_flat_rounded),
      ProfitVerdict.loss => (AppColors.loss, Icons.trending_down_rounded),
    };
    final args = {
      'profit': money(context, r.netProfit.abs()),
      'margin': Fmt.percent(r.profitMargin),
      'min': r.minimumSellingPrice == null ? '—' : money(context, r.minimumSellingPrice!),
      'suggested': r.suggestedPrice == null ? '—' : money(context, r.suggestedPrice!),
      'target': Fmt.percent(r.input.targetMargin),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [VerdictBadge(r.verdict)]),
                const SizedBox(height: 8),
                Text(context.tr('rec_${r.verdict.name}', args), style: const TextStyle(height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
