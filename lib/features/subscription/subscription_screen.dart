import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/purchase_service.dart';
import '../../domain/models/plan.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

const planFeatures = <Plan, List<String>>{
  Plan.free: ['pf_free_products', 'pf_basic_calc', 'pf_simple_dashboard'],
  Plan.pro: ['pf_unlimited', 'pf_adv_reports', 'pf_compare', 'pf_expenses', 'pf_export'],
  Plan.business: ['pf_all_pro', 'pf_ai', 'pf_adv_reports', 'pf_extra_tools'],
};

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  Plan? _busy;
  Map<Plan, String> _prices = {};

  @override
  void initState() {
    super.initState();
    ref.read(purchaseServiceProvider).localizedPrices().then((p) {
      if (mounted) setState(() => _prices = p);
    });
  }

  Future<void> _buy(Plan plan) async {
    final svc = ref.read(purchaseServiceProvider);
    if (svc.isDemo) {
      final ok = await confirmDialog(context, title: context.tr('demo_purchase_title'), message: context.tr('demo_purchase_body'));
      if (!ok) return;
    }
    setState(() => _busy = plan);
    try {
      final outcome = await svc.buy(plan);
      await ref.read(storeProvider.notifier).applyPurchase(outcome);
      if (mounted) showSnack(context, context.tr('subscribed_success', {'plan': context.tr('plan_${outcome.plan.name}')}));
    } on PurchaseFailure catch (e) {
      if (mounted && e.code != PurchaseError.cancelled) {
        showSnack(context, context.tr('purchase_err_${e.code.name}'), error: true);
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('err_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _restore() async {
    try {
      final r = await ref.read(purchaseServiceProvider).restore();
      if (r != null) {
        await ref.read(storeProvider.notifier).applyPurchase(r);
        if (mounted) showSnack(context, context.tr('restored'));
      } else if (mounted) {
        showSnack(context, context.tr('nothing_to_restore'));
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('err_generic'), error: true);
    }
  }

  Future<void> _manage() async {
    final uri = defaultTargetPlatform == TargetPlatform.iOS
        ? Uri.parse('https://apps.apple.com/account/subscriptions')
        : Uri.parse('https://play.google.com/store/account/subscriptions');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(entitlementsProvider).plan;
    final profile = ref.watch(storeProvider).value?.profile;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('plans'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(context.tr('plans_subtitle'), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          for (final plan in Plan.values) ...[
            _PlanCard(
              plan: plan,
              current: current == plan,
              price: _prices[plan],
              busy: _busy == plan,
              highlighted: plan == Plan.pro,
              onSelect: plan == Plan.free || current == plan || _busy != null ? null : () => _buy(plan),
            ),
            const SizedBox(height: 12),
          ],
          if (current != Plan.free && profile?.planExpiresAt != null)
            Text(
              context.tr('renews_on', {'date': Fmt.date(profile!.planExpiresAt!, context.langCode)}),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(onPressed: _restore, child: Text(context.tr('restore_purchases'))),
              if (current != Plan.free) TextButton(onPressed: _manage, child: Text(context.tr('manage_subscription'))),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('subscription_legal'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(onPressed: () => launchUrl(Uri.parse(Env.termsUrl)), child: Text(context.tr('terms'))),
              TextButton(onPressed: () => launchUrl(Uri.parse(Env.privacyUrl)), child: Text(context.tr('privacy_policy'))),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.current,
    required this.price,
    required this.busy,
    required this.highlighted,
    required this.onSelect,
  });
  final Plan plan;
  final bool current;
  final String? price;
  final bool busy;
  final bool highlighted;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sar = Entitlements.monthlyPriceSar[plan]!;
    final priceText = plan == Plan.free
        ? context.tr('free')
        : (price ?? context.tr('price_per_month', {'p': sar.toStringAsFixed(0)}));
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: highlighted ? t.colorScheme.primary : t.dividerColor, width: highlighted ? 2 : 1),
        color: t.colorScheme.surface,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(context.tr('plan_${plan.name}'), style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              if (highlighted)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: t.colorScheme.primary, borderRadius: BorderRadius.circular(8)),
                  child: Text(context.tr('most_popular'), style: TextStyle(color: t.colorScheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              const Spacer(),
              if (current)
                Chip(label: Text(context.tr('current_plan')), visualDensity: VisualDensity.compact),
            ],
          ),
          const SizedBox(height: 4),
          Text(priceText, style: t.textTheme.headlineSmall?.copyWith(color: t.colorScheme.primary, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final f in planFeatures[plan]!)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 18, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(child: Text(context.tr(f))),
                ],
              ),
            ),
          if (plan != Plan.free) ...[
            const SizedBox(height: 14),
            FilledButton(
              onPressed: onSelect,
              child: busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                  : Text(context.tr(current ? 'current_plan' : 'subscribe')),
            ),
          ],
        ],
      ),
    );
  }
}
