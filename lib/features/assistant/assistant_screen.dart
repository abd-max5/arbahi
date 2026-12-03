import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/assistant_service.dart';
import '../../domain/analytics/store_analytics.dart';
import '../../domain/assistant/insights_engine.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/plan.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});
  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _chat = [];
  bool _thinking = false;
  double _shippingIncrease = 0.20;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _ask(String q) async {
    final question = q.trim();
    if (question.isEmpty || _thinking) return;
    final data = ref.read(storeProvider).value!;
    final month = StoreAnalytics.summarize(
      sales: data.sales,
      expenses: data.expenses,
      range: DateRange.lastDays(30, DateTime.now()),
    );
    final history = List<ChatMessage>.of(_chat);
    setState(() {
      _chat.add(ChatMessage(fromUser: true, text: question));
      _thinking = true;
      _input.clear();
    });
    try {
      final answer = await ref.read(assistantServiceProvider).ask(
            question: question,
            context: InsightsEngine.buildAiContext(
              products: data.products,
              month: month,
              storeType: data.profile.storeType.name,
            ),
            history: history,
          );
      if (mounted) setState(() => _chat.add(ChatMessage(fromUser: false, text: answer)));
    } on AssistantFailure catch (e) {
      if (mounted) {
        setState(() => _chat.add(ChatMessage(fromUser: false, text: context.tr('ai_err_${e.code.name}'))));
      }
    } finally {
      if (mounted) setState(() => _thinking = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider).value;
    final aiAvailable = ref.watch(assistantServiceProvider).available;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('assistant'))),
      body: PlanGate(
        feature: Feature.aiAssistant,
        child: data == null
            ? const SizedBox.shrink()
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: [
                        _SummaryCard(),
                        SectionHeader(context.tr('insights')),
                        ..._insightCards(context),
                        SectionHeader(context.tr('shipping_simulator')),
                        _shippingSim(context),
                        SectionHeader(context.tr('ask_assistant')),
                        if (!aiAvailable)
                          Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('ai_err_offline')))),
                        if (_chat.isEmpty && aiAvailable)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final k in ['ai_q_summary', 'ai_q_losing', 'ai_q_pricing', 'ai_q_margin'])
                                ActionChip(label: Text(context.tr(k)), onPressed: () => _ask(context.tr(k))),
                            ],
                          ),
                        for (final m in _chat) _Bubble(message: m),
                        if (_thinking)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Align(alignment: AlignmentDirectional.centerStart, child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
                          ),
                      ],
                    ),
                  ),
                  if (aiAvailable)
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _input,
                                minLines: 1,
                                maxLines: 4,
                                maxLength: 1500,
                                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                                textInputAction: TextInputAction.send,
                                onSubmitted: _ask,
                                decoration: InputDecoration(hintText: context.tr('ask_hint')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              onPressed: _thinking ? null : () => _ask(_input.text),
                              icon: const Icon(Icons.send_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  List<Widget> _insightCards(BuildContext context) {
    final data = ref.read(storeProvider).value!;
    final month = StoreAnalytics.summarize(
      sales: data.sales,
      expenses: data.expenses,
      range: DateRange.lastDays(30, DateTime.now()),
    );
    final insights = InsightsEngine.analyze(products: data.products, period: month);
    if (insights.isEmpty) {
      return [Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('no_insights'))))];
    }
    return [for (final i in insights.take(12)) _InsightCard(insight: i)];
  }

  Widget _shippingSim(BuildContext context) {
    final products = ref.read(storeProvider).value!.products;
    final s = InsightsEngine.shippingSensitivity(products, _shippingIncrease);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('if_shipping_rises', {'p': Fmt.percent(_shippingIncrease)})),
            Slider(
              value: _shippingIncrease,
              min: 0,
              max: 1,
              divisions: 20,
              label: Fmt.percent(_shippingIncrease),
              onChanged: (v) => setState(() => _shippingIncrease = v),
            ),
            if (s == null)
              Text(context.tr('no_products_title'))
            else ...[
              _kv(context, context.tr('unit_profit_total_now'), money(context, s.profitBefore)),
              _kv(context, context.tr('unit_profit_total_after'), money(context, s.profitAfter), color: profitColor(s.profitAfter)),
              _kv(context, context.tr('profit_drop'), Fmt.percent(s.profitDropPercent), color: s.profitDropPercent > 0 ? AppColors.loss : null),
              _kv(context, context.tr('products_turning_losing'), '${s.productsTurningLosing}'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [Expanded(child: Text(k)), Text(v, style: TextStyle(fontWeight: FontWeight.w700, color: color))]),
      );
}

class _SummaryCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(storeProvider).value!;
    final c = StoreAnalytics.compare(sales: data.sales, expenses: data.expenses, period: ReportPeriod.monthly, ref: DateTime.now());
    final cur = c.current;
    final losing = StoreAnalytics.losingProducts(data.products).length;
    final text = context.tr('ai_simple_summary', {
      'sales': money(context, cur.revenue),
      'profit': money(context, cur.netProfit),
      'margin': Fmt.percent(cur.margin),
      'orders': '${cur.orders}',
      'losing': '$losing',
    });
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryLight]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.auto_awesome, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, height: 1.6))),
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.insight});
  final Insight insight;

  @override
  Widget build(BuildContext context) {
    final i = insight;
    final (color, icon) = switch (i.severity) {
      InsightSeverity.critical => (AppColors.loss, Icons.error_outline),
      InsightSeverity.warning => (AppColors.warning, Icons.warning_amber_rounded),
      InsightSeverity.info => (AppColors.info, Icons.info_outline),
      InsightSeverity.positive => (AppColors.success, Icons.verified_outlined),
    };
    String m(String k) {
      final v = i.values[k];
      return v == null || v.isNaN ? '—' : money(context, v);
    }

    String p(String k) => Fmt.percent(i.values[k]);
    final topCat = (i.values['topCategory'] ?? -1).toInt();
    final args = <String, String>{
      'name': i.product?.name ?? '',
      'loss': m('loss'),
      'min': m('minPrice'),
      'suggested': m('suggestedPrice'),
      'margin': p('margin'),
      'target': p('targetMargin'),
      'share': p('share'),
      'maxAd': m('maxAd'),
      'increase': p('increase'),
      'drop': p('drop'),
      'n': '${(i.values['turnLosing'] ?? 0).toInt()}',
      'category': topCat >= 0 ? context.tr('exp_${ExpenseCategory.values[topCat].name}') : '',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: i.product == null ? null : () => context.push('/products/${i.product!.id}'),
          leading: Icon(icon, color: color),
          title: Text(context.tr('ins_${i.kind.name}_title', args), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              context.tr(
                i.kind == InsightKind.shippingSensitivity && (i.values['turnLosing'] ?? 0) == 0
                    ? 'ins_shippingSensitivity_body_none'
                    : 'ins_${i.kind.name}_body',
                args,
              ),
              style: const TextStyle(height: 1.5),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final ChatMessage message;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final mine = message.fromUser;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: mine ? t.colorScheme.primary : t.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: mine ? null : Border.all(color: t.dividerColor),
        ),
        child: SelectableText(
          message.text,
          style: TextStyle(color: mine ? t.colorScheme.onPrimary : null, height: 1.55),
        ),
      ),
    );
  }
}
