import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/profit_calculator.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// حاسبة الأرباح. تُستخدم كتبويب (حساب سريع ثم حفظ) وكشاشة إضافة/تعديل منتج.
class CalculatorScreen extends StatefulWidget {
  final Product? product;
  final bool asTab;
  const CalculatorScreen({super.key, this.product, this.asTab = false});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _F {
  final String key;
  final String label;
  final String suffix;
  final String? hint;
  const _F(this.key, this.label, {this.suffix = 'ر.س', this.hint});
}

const _main = [
  _F('selling_price', 'سعر البيع'),
  _F('product_cost', 'تكلفة شراء المنتج'),
  _F('shipping_cost', 'تكلفة الشحن'),
  _F('ad_cost_per_order', 'تكلفة الإعلان لكل طلب'),
];

const _extra = [
  _F('packaging_cost', 'تكلفة التغليف'),
  _F('payment_gateway_percent', 'عمولة بوابة الدفع', suffix: '%', hint: 'مثال: 2.5'),
  _F('payment_gateway_fixed', 'رسم ثابت لكل عملية دفع', hint: 'مثال: 1'),
  _F('platform_percent', 'عمولة المنصة', suffix: '%', hint: 'سلة، زد...'),
  _F('discount', 'الخصم لكل طلب'),
  _F('tax_percent', 'الضريبة', suffix: '%', hint: 'القيمة المضافة 15'),
  _F('return_rate_percent', 'نسبة المرتجعات', suffix: '%'),
  _F('cost_per_return', 'تكلفة المرتجع الواحد'),
];

const _monthlyKey = 'monthly_fixed';

class _CalculatorScreenState extends State<CalculatorScreen> {
  final _name = TextEditingController();
  final _category = TextEditingController();
  final _c = <String, TextEditingController>{};
  bool _includesTax = false;
  bool _showExtra = false;
  bool _saving = false;
  String? _editingId;

  @override
  void initState() {
    super.initState();
    for (final f in [..._main, ..._extra, const _F(_monthlyKey, '')]) {
      _c[f.key] = TextEditingController()..addListener(_refresh);
    }
    _load(widget.product);
  }

  void _load(Product? p) {
    _editingId = p?.id;
    _name.text = p?.name ?? '';
    _category.text = p?.category ?? '';
    final j = p?.costs.toJson() ?? {};
    for (final e in _c.entries) {
      final v = j[e.key];
      e.value.text = (v is num && v != 0) ? _clean(v) : '';
    }
    _includesTax = p?.costs.priceIncludesTax ?? false;
    _showExtra = p != null &&
        _extra.any((f) => (j[f.key] as num? ?? 0) != 0);
  }

  String _clean(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  void _refresh() => setState(() {});

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _name.dispose();
    _category.dispose();
    super.dispose();
  }

  double? _v(String k) => parseNum(_c[k]!.text);

  ProfitInput? get _input {
    final vals = <String, double>{};
    for (final k in _c.keys) {
      final v = _v(k);
      if (v == null) return null;
      vals[k] = v;
    }
    return ProfitInput(
      sellingPrice: vals['selling_price']!,
      productCost: vals['product_cost']!,
      shippingCost: vals['shipping_cost']!,
      packagingCost: vals['packaging_cost']!,
      paymentGatewayPercent: vals['payment_gateway_percent']!,
      paymentGatewayFixed: vals['payment_gateway_fixed']!,
      platformPercent: vals['platform_percent']!,
      adCostPerOrder: vals['ad_cost_per_order']!,
      taxPercent: vals['tax_percent']!,
      priceIncludesTax: _includesTax,
      discount: vals['discount']!,
      returnRatePercent: vals['return_rate_percent']!,
      costPerReturn: vals['cost_per_return']!,
      monthlyFixedCosts: vals[_monthlyKey]!,
    );
  }

  Future<void> _save() async {
    final input = _input;
    final err = input == null ? 'تحقق من الأرقام المدخلة' : input.validate();
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'أدخل اسم المنتج', error: true);
      return;
    }
    if (err != null) {
      showSnack(context, err, error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().saveProduct(
            id: _editingId,
            name: _name.text.trim(),
            category:
                _category.text.trim().isEmpty ? null : _category.text.trim(),
            costs: input!,
          );
      if (!mounted) return;
      showSnack(context, _editingId == null ? 'تم حفظ المنتج' : 'تم تحديث المنتج');
      if (widget.asTab) {
        setState(() => _load(null));
      } else {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر الحفظ، حاول مرة أخرى', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(_F f) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _c[f.key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.,٫]')),
          ],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: f.label,
            hintText: f.hint ?? '0',
            suffixText: f.suffix,
            errorText: _v(f.key) == null ? 'رقم غير صالح' : null,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final input = _input;
    final valid = input != null && input.validate() == null;
    final result = valid ? ProfitCalculator.calculate(input) : null;
    final t = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.asTab
            ? 'حاسبة الأرباح'
            : (_editingId == null ? 'منتج جديد' : 'تعديل المنتج')),
        actions: [
          if (widget.asTab && _c['selling_price']!.text.isNotEmpty)
            TextButton(
                onPressed: () => setState(() => _load(null)),
                child: const Text('مسح')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          _ResultCard(result: result, hasPrice: _c['selling_price']!.text.isNotEmpty,
              error: input == null ? null : input.validate()),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'اسم المنتج'),
          ),
          const SizedBox(height: 12),
          for (final f in _main) _field(f),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _showExtra = !_showExtra),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Icon(_showExtra ? Icons.expand_less : Icons.expand_more,
                    color: t.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      'تكاليف إضافية (التغليف، العمولات، الضريبة، المرتجعات)',
                      style: TextStyle(
                          color: t.colorScheme.primary,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
          if (_showExtra) ...[
            const SizedBox(height: 8),
            for (final f in _extra) ...[
              _field(f),
              if (f.key == 'tax_percent')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(spacing: 8, children: [
                    ChoiceChip(
                      label: const Text('السعر شامل الضريبة'),
                      selected: _includesTax,
                      onSelected: (v) => setState(() => _includesTax = v),
                    ),
                    ActionChip(
                      label: const Text('ضريبة 15%'),
                      onPressed: () => setState(() {
                        _c['tax_percent']!.text = '15';
                        _includesTax = true;
                      }),
                    ),
                  ]),
                ),
            ],
            TextField(
              controller: _category,
              decoration: const InputDecoration(labelText: 'التصنيف (اختياري)'),
            ),
            const SizedBox(height: 12),
            _field(const _F(_monthlyKey, 'مصاريف المتجر الشهرية الثابتة',
                hint: 'لحساب نقطة التعادل')),
          ],
          if (result != null) _Breakdown(input: input!, r: result),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            label: Text(_editingId == null ? 'حفظ كمنتج' : 'حفظ التعديلات'),
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final ProfitResult? result;
  final bool hasPrice;
  final String? error;
  const _ResultCard({required this.result, required this.hasPrice, this.error});

  @override
  Widget build(BuildContext context) {
    final r = result;
    final color = r == null
        ? ArbahiColors.green800
        : (r.netProfit < 0 ? ArbahiColors.loss : ArbahiColors.green800);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: r == null
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('صافي الربح لكل طلب',
                    style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                Text(hasPrice ? (error ?? 'تحقق من الأرقام') : 'أدخل سعر البيع والتكاليف',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(
                      child: Text('صافي الربح لكل طلب',
                          style: TextStyle(color: Colors.white70))),
                  _Verdict(r.verdict),
                ]),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(sar(r.netProfit),
                      style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  _mini('هامش الربح', pct(r.marginPercent)),
                  _mini('العائد على التكلفة', pct(r.roiPercent)),
                  _mini('إجمالي التكلفة', sarPlain(r.totalCost)),
                ]),
              ]),
      ),
    );
  }

  Widget _mini(String l, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text(v,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15)),
        ]),
      );
}

class _Verdict extends StatelessWidget {
  final ProfitVerdict v;
  const _Verdict(this.v);
  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (v) {
      ProfitVerdict.loss => ('خاسر', Icons.trending_down),
      ProfitVerdict.breakEven => ('تعادل', Icons.trending_flat),
      ProfitVerdict.weak => ('هامش ضعيف', Icons.warning_amber_rounded),
      ProfitVerdict.good => ('مربح', Icons.trending_up),
      ProfitVerdict.excellent => ('ممتاز', Icons.star_rounded),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: Colors.white),
        const SizedBox(width: 4),
        Text(label,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _Breakdown extends StatelessWidget {
  final ProfitInput input;
  final ProfitResult r;
  const _Breakdown({required this.input, required this.r});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget row(String l, String v, {Color? c, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(flex: 3, child: Text(l)),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Text(v,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                      color: c,
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('التوصية'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lightbulb_outline, color: t.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(r.recommendation)),
          ]),
        ),
      ),
      const SectionTitle('تفاصيل الحساب'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            row('سعر البيع بعد الخصم', sar(r.effectivePrice)),
            if (r.taxAmount > 0) row('− الضريبة', sar(r.taxAmount)),
            row('صافي الإيراد', sar(r.netRevenue), bold: true),
            const Divider(),
            row('تكلفة المنتج', sar(input.productCost)),
            row('الشحن', sar(input.shippingCost)),
            if (input.packagingCost > 0) row('التغليف', sar(input.packagingCost)),
            row('الإعلان', sar(input.adCostPerOrder)),
            if (r.paymentGatewayFee > 0) row('عمولة بوابة الدفع', sar(r.paymentGatewayFee)),
            if (r.platformFee > 0) row('عمولة المنصة', sar(r.platformFee)),
            if (r.returnsCost > 0) row('تكلفة المرتجعات (متوسط)', sar(r.returnsCost)),
            row('إجمالي التكلفة', sar(r.totalCost), bold: true),
            const Divider(),
            row('صافي الربح', sar(r.netProfit),
                c: ArbahiColors.forValue(r.netProfit), bold: true),
          ]),
        ),
      ),
      const SectionTitle('مؤشرات التسعير'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            row('الحد الأدنى لسعر البيع (بلا خسارة)',
                r.minimumSellingPrice == null ? '-' : sar(r.minimumSellingPrice!)),
            row('السعر المقترح لهامش 30%',
                r.suggestedPrice == null ? '-' : sar(r.suggestedPrice!)),
            row('أقصى إعلان لكل طلب قبل الخسارة', sar(r.maxAdCostPerOrder)),
            row(
                'نقطة التعادل الشهرية',
                r.breakEvenOrders != null
                    ? '${count(r.breakEvenOrders!)} طلب'
                    : (input.monthlyFixedCosts > 0
                        ? 'غير ممكنة (المنتج خاسر)'
                        : 'أدخل المصاريف الشهرية')),
          ]),
        ),
      ),
    ]);
  }
}
