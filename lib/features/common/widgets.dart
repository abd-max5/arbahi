import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../domain/calculator/profit_calculator.dart';
import '../../domain/models/plan.dart';
import '../../state/providers.dart';

/// شعار أرباحي.
class ArbahiLogo extends StatelessWidget {
  const ArbahiLogo({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryLight, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final bar = Paint()..color = Colors.white.withValues(alpha: 0.35);
    final w = s.width;
    final bw = w * 0.12;
    final base = s.height * 0.76;
    final heights = [0.22, 0.34, 0.48];
    for (var i = 0; i < 3; i++) {
      final x = w * (0.24 + i * 0.2);
      canvas.drawRRect(
        RRect.fromLTRBR(x, base - s.height * heights[i], x + bw, base,
            Radius.circular(bw / 3)),
        bar,
      );
    }
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = w * 0.07
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(w * 0.2, s.height * 0.6)
      ..lineTo(w * 0.42, s.height * 0.44)
      ..lineTo(w * 0.56, s.height * 0.52)
      ..lineTo(w * 0.8, s.height * 0.26);
    canvas.drawPath(path, line);
    canvas.drawCircle(Offset(w * 0.8, s.height * 0.26), w * 0.06,
        Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
    this.change,
    this.invertChange = false,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;
  final double? change;

  /// للتكاليف: الزيادة سيئة.
  final bool invertChange;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: t.colorScheme.primary),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: t.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor,
                ),
              ),
            ),
            if (change != null) ...[
              const SizedBox(height: 4),
              ChangeChip(change: change!, invert: invertChange),
            ],
          ],
        ),
      ),
    );
  }
}

class ChangeChip extends StatelessWidget {
  const ChangeChip({super.key, required this.change, this.invert = false});
  final double change;
  final bool invert;

  @override
  Widget build(BuildContext context) {
    final good = invert ? change < 0 : change > 0;
    final color = change.abs() < 0.0005
        ? Colors.grey
        : (good ? AppColors.success : AppColors.loss);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          change >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
          size: 14,
          color: color,
        ),
        Text(
          Fmt.percent(change.abs()),
          style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

class VerdictBadge extends StatelessWidget {
  const VerdictBadge(this.verdict, {super.key});
  final ProfitVerdict verdict;

  @override
  Widget build(BuildContext context) {
    final (color, key) = switch (verdict) {
      ProfitVerdict.excellent => (AppColors.success, 'verdict_excellent'),
      ProfitVerdict.good => (AppColors.success, 'verdict_good'),
      ProfitVerdict.weak => (AppColors.warning, 'verdict_weak'),
      ProfitVerdict.breakEven => (AppColors.warning, 'verdict_break_even'),
      ProfitVerdict.loss => (AppColors.loss, 'verdict_loss'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        context.tr(key),
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: t.colorScheme.primary.withValues(alpha: 0.1),
              child: Icon(icon, size: 34, color: t.colorScheme.primary),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: t.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!,
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodyMedium
                      ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// يعرض المحتوى إن كانت الميزة متاحة في الباقة، وإلا بطاقة ترقية.
class PlanGate extends ConsumerWidget {
  const PlanGate({super.key, required this.feature, required this.child});
  final Feature feature;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ent = ref.watch(entitlementsProvider);
    if (ent.has(feature)) return child;
    return UpgradeCard(feature: feature);
  }
}

class UpgradeCard extends StatelessWidget {
  const UpgradeCard({super.key, required this.feature, this.compact = false});
  final Feature feature;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final plan = Entitlements.requiredPlanFor(feature);
    final t = Theme.of(context);
    final content = Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded, size: 36, color: t.colorScheme.primary),
            const SizedBox(height: 10),
            Text(
              context.tr('feature_${feature.name}'),
              textAlign: TextAlign.center,
              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr('available_in', {'plan': context.tr('plan_${plan.name}')}),
              textAlign: TextAlign.center,
              style: t.textTheme.bodyMedium
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => context.push('/subscription'),
              icon: const Icon(Icons.workspace_premium_outlined),
              label: Text(context.tr('upgrade_now')),
            ),
          ],
        ),
      ),
    );
    if (compact) return content;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: content,
      ),
    );
  }
}

/// حقل رقمي يقبل الأرقام العربية والإنجليزية.
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.helper,
    this.onChanged,
    this.validator,
    this.autofocus = false,
    this.textInputAction = TextInputAction.next,
  });

  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? helper;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final bool autofocus;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: textInputAction,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.,٫٬]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: helper,
        helperMaxLines: 2,
      ),
      onChanged: onChanged,
      validator: validator,
    );
  }
}

String money(BuildContext context, double v, {bool compact = false}) =>
    Fmt.money(v, ar: context.isAr, compact: compact);

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.loss : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirm,
  bool destructive = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(context.tr('cancel')),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: AppColors.loss,
                  minimumSize: const Size(80, 44),
                )
              : FilledButton.styleFrom(minimumSize: const Size(80, 44)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm ?? context.tr('confirm')),
        ),
      ],
    ),
  );
  return r ?? false;
}
