import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

const storeTypes = [
  'عطور وتجميل', 'أزياء وعبايات', 'إلكترونيات', 'منزل ومطبخ',
  'أطعمة وقهوة', 'هدايا', 'منتجات رقمية', 'أخرى'
];
const storeSizes = ['أبدأ الآن', 'أقل من 100 طلب شهرياً', '100 - 1000 طلب', 'أكثر من 1000 طلب'];

class OnboardingScreen extends StatefulWidget {
  final bool editing;
  const OnboardingScreen({super.key, this.editing = false});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  String? _type;
  String? _size;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = context.read<AppState>().profile;
    if (p != null) {
      _name.text = p.storeName;
      _type = p.storeType;
      _size = p.storeSize;
    }
  }

  Future<void> _save({bool demo = false}) async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'أدخل اسم متجرك', error: true);
      return;
    }
    setState(() => _busy = true);
    final s = context.read<AppState>();
    try {
      await s.saveProfile(StoreProfile(
          storeName: _name.text.trim(), storeType: _type, storeSize: _size));
      if (demo) await s.seedDemo();
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر الحفظ', error: true);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (widget.editing) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final demo = context.read<AppState>().demoMode;
    return Scaffold(
      appBar: widget.editing ? AppBar(title: const Text('بيانات المتجر')) : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (!widget.editing) ...[
                  const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: ArbahiLogo(size: 52)),
                  const SizedBox(height: 20),
                ],
                Text(widget.editing ? 'عدّل بيانات متجرك' : 'لنجهّز متجرك',
                    style: t.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('معلومات بسيطة تساعدنا نعرض لك أرقاماً أدق.',
                    style: t.textTheme.bodyMedium
                        ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 24),
                TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'اسم المتجر')),
                const SectionTitle('نوع المتجر'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final x in storeTypes)
                    ChoiceChip(
                        label: Text(x),
                        selected: _type == x,
                        onSelected: (_) => setState(() => _type = x)),
                ]),
                const SectionTitle('حجم المتجر'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final x in storeSizes)
                    ChoiceChip(
                        label: Text(x),
                        selected: _size == x,
                        onSelected: (_) => setState(() => _size = x)),
                ]),
                const SizedBox(height: 32),
                FilledButton(
                    onPressed: _busy ? null : () => _save(),
                    child: Text(widget.editing ? 'حفظ' : 'ابدأ')),
                if (demo && !widget.editing) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _save(demo: true),
                      child: const Text('ابدأ مع بيانات تجريبية')),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
