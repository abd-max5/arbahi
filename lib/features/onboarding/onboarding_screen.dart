import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/utils/format.dart';
import '../../domain/models/store_profile.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

/// إعداد الملف الشخصي ونوع المتجر وحجمه، مع القيم الافتراضية للتكاليف.
/// تُستخدم أيضاً لتعديل الملف من الإعدادات ([editMode]).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.editMode = false});
  final bool editMode;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _store;
  late final TextEditingController _gwPct;
  late final TextEditingController _gwFixed;
  late final TextEditingController _platform;
  late final TextEditingController _shipping;
  late final TextEditingController _packaging;
  late StoreType _type;
  late StoreSize _size;
  late bool _vat;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(storeProvider).value!.profile;
    _name = TextEditingController(text: p.fullName);
    _store = TextEditingController(text: p.storeName);
    _gwPct = TextEditingController(text: _fmt(p.defaultGatewayPercent * 100));
    _gwFixed = TextEditingController(text: _fmt(p.defaultGatewayFixed));
    _platform = TextEditingController(text: _fmt(p.defaultPlatformPercent * 100));
    _shipping = TextEditingController(text: _fmt(p.defaultShipping));
    _packaging = TextEditingController(text: _fmt(p.defaultPackaging));
    _type = p.storeType;
    _size = p.storeSize;
    _vat = p.vatRegistered;
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void dispose() {
    for (final c in [_name, _store, _gwPct, _gwFixed, _platform, _shipping, _packaging]) {
      c.dispose();
    }
    super.dispose();
  }

  double _n(TextEditingController c) => parseLocalizedNumber(c.text) ?? 0;

  String? _pctValidator(String? v) {
    final x = parseLocalizedNumber(v ?? '') ?? 0;
    return (x < 0 || x >= 100) ? context.tr('err_percent') : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ctrl = ref.read(storeProvider.notifier);
    final p = ref.read(storeProvider).value!.profile;
    try {
      await ctrl.saveProfile(
        p.copyWith(
          fullName: _name.text.trim(),
          storeName: _store.text.trim(),
          storeType: _type,
          storeSize: _size,
          vatRegistered: _vat,
          defaultGatewayPercent: _n(_gwPct) / 100,
          defaultGatewayFixed: _n(_gwFixed),
          defaultPlatformPercent: _n(_platform) / 100,
          defaultShipping: _n(_shipping),
          defaultPackaging: _n(_packaging),
          onboarded: true,
        ),
      );
      if (!mounted) return;
      if (widget.editMode) {
        showSnack(context, context.tr('saved'));
        context.pop();
      } else {
        context.go('/home');
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('err_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(widget.editMode ? 'store_profile' : 'setup_store')),
        automaticallyImplyLeading: widget.editMode,
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (!widget.editMode) ...[
              Text(context.tr('setup_store_subtitle'),
                  style: t.textTheme.bodyMedium
                      ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 20),
            ],
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: context.tr('full_name')),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? context.tr('err_required') : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _store,
              decoration: InputDecoration(labelText: context.tr('store_name')),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? context.tr('err_required') : null,
            ),
            SectionHeader(context.tr('store_type')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final st in StoreType.values)
                  ChoiceChip(
                    label: Text(context.tr('store_type_${st.name}')),
                    selected: _type == st,
                    onSelected: (_) => setState(() => _type = st),
                  ),
              ],
            ),
            SectionHeader(context.tr('store_size')),
            SegmentedButton<StoreSize>(
              segments: [
                for (final s in StoreSize.values)
                  ButtonSegment(
                    value: s,
                    label: Text(context.tr('store_size_${s.name}'),
                        textAlign: TextAlign.center),
                  ),
              ],
              selected: {_size},
              onSelectionChanged: (v) => setState(() => _size = v.first),
              showSelectedIcon: false,
            ),
            SectionHeader(context.tr('default_costs')),
            Text(context.tr('default_costs_hint'),
                style: t.textTheme.bodySmall
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            SwitchListTile(
              value: _vat,
              onChanged: (v) => setState(() => _vat = v),
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('vat_registered')),
              subtitle: Text(context.tr('vat_registered_hint')),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: NumberField(
                    controller: _gwPct,
                    label: context.tr('gateway_percent'),
                    suffix: '%',
                    validator: _pctValidator,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumberField(
                    controller: _gwFixed,
                    label: context.tr('gateway_fixed'),
                    suffix: context.tr('sar'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            NumberField(
              controller: _platform,
              label: context.tr('platform_percent'),
              suffix: '%',
              validator: _pctValidator,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: NumberField(
                    controller: _shipping,
                    label: context.tr('shipping_cost'),
                    suffix: context.tr('sar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NumberField(
                    controller: _packaging,
                    label: context.tr('packaging_cost'),
                    suffix: context.tr('sar'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(context.tr(widget.editMode ? 'save' : 'start_now')),
            ),
          ],
        ),
      ),
    );
  }
}
