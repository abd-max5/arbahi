import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/utils/format.dart';
import '../../domain/analytics/store_analytics.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/plan.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

const expenseIcons = <ExpenseCategory, IconData>{
  ExpenseCategory.marketing: Icons.campaign_outlined,
  ExpenseCategory.shipping: Icons.local_shipping_outlined,
  ExpenseCategory.storage: Icons.warehouse_outlined,
  ExpenseCategory.packaging: Icons.inventory_outlined,
  ExpenseCategory.subscriptions: Icons.subscriptions_outlined,
  ExpenseCategory.salaries: Icons.groups_outlined,
  ExpenseCategory.operations: Icons.settings_suggest_outlined,
  ExpenseCategory.platformFees: Icons.account_balance_outlined,
};

const expenseColors = <ExpenseCategory, Color>{
  ExpenseCategory.marketing: Color(0xFF0891B2),
  ExpenseCategory.shipping: Color(0xFF2563EB),
  ExpenseCategory.storage: Color(0xFF7C3AED),
  ExpenseCategory.packaging: Color(0xFFDB2777),
  ExpenseCategory.subscriptions: Color(0xFFD97706),
  ExpenseCategory.salaries: Color(0xFF0B4D33),
  ExpenseCategory.operations: Color(0xFF64748B),
  ExpenseCategory.platformFees: Color(0xFFDC2626),
};

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key, this.openAdd = false});
  final bool openAdd;
  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    if (widget.openAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(entitlementsProvider).has(Feature.expenseAnalysis)) {
          _openEditor();
        }
      });
    }
  }

  void _openEditor([Expense? e]) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => ExpenseEditor(expense: e),
      );

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(storeProvider).value;
    final ent = ref.watch(entitlementsProvider);
    final range = DateRange.forPeriod(ReportPeriod.monthly, _month);
    final list = (data?.expenses ?? const <Expense>[]).where((e) => range.contains(e.spentAt)).toList();
    final summary = StoreAnalytics.summarize(sales: data?.sales ?? const [], expenses: data?.expenses ?? const [], range: range);
    final total = summary.expenses;
    final byCat = summary.expensesByCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('expenses'))),
      floatingActionButton: ent.has(Feature.expenseAnalysis)
          ? FloatingActionButton.extended(
              onPressed: _openEditor,
              icon: const Icon(Icons.add),
              label: Text(context.tr('add_expense')),
            )
          : null,
      body: PlanGate(
        feature: Feature.expenseAnalysis,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                ),
                Expanded(
                  child: Text(
                    Fmt.monthYear(_month, context.langCode),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                ),
              ],
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(context.tr('total_expenses')),
                    const SizedBox(height: 4),
                    Text(money(context, total), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    if (summary.revenue > 0)
                      Text(context.tr('of_sales', {'p': Fmt.percent(total / summary.revenue)}),
                          style: Theme.of(context).textTheme.bodySmall),
                    if (byCat.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 170,
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 46,
                            sections: [
                              for (final e in byCat)
                                PieChartSectionData(
                                  value: e.value,
                                  color: expenseColors[e.key],
                                  radius: 36,
                                  title: Fmt.percent(e.value / total),
                                  titleStyle: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (byCat.isNotEmpty) ...[
              SectionHeader(context.tr('by_category')),
              Card(
                child: Column(
                  children: [
                    for (final e in byCat)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: expenseColors[e.key]!.withValues(alpha: 0.12),
                          child: Icon(expenseIcons[e.key], color: expenseColors[e.key], size: 20),
                        ),
                        title: Text(context.tr('exp_${e.key.name}')),
                        subtitle: LinearProgressIndicator(
                          value: e.value / total,
                          color: expenseColors[e.key],
                          borderRadius: BorderRadius.circular(4),
                        ),
                        trailing: Text(money(context, e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
              ),
            ],
            SectionHeader(context.tr('expense_log')),
            if (list.isEmpty)
              Card(child: EmptyState(icon: Icons.receipt_long_outlined, title: context.tr('no_expenses')))
            else
              Card(
                child: Column(
                  children: [
                    for (final e in list)
                      ListTile(
                        onTap: () => _openEditor(e),
                        leading: Icon(expenseIcons[e.category], color: expenseColors[e.category]),
                        title: Text(e.note.isEmpty ? context.tr('exp_${e.category.name}') : e.note),
                        subtitle: Text('${context.tr('exp_${e.category.name}')} · ${Fmt.date(e.spentAt, context.langCode)}'),
                        trailing: Text(money(context, e.amount)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ExpenseEditor extends ConsumerStatefulWidget {
  const ExpenseEditor({super.key, this.expense});
  final Expense? expense;
  @override
  ConsumerState<ExpenseEditor> createState() => _ExpenseEditorState();
}

class _ExpenseEditorState extends ConsumerState<ExpenseEditor> {
  late ExpenseCategory _cat = widget.expense?.category ?? ExpenseCategory.marketing;
  late final _amount = TextEditingController(text: widget.expense?.amount.toString() ?? '');
  late final _note = TextEditingController(text: widget.expense?.note ?? '');
  late DateTime _date = widget.expense?.spentAt ?? DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr(widget.expense == null ? 'add_expense' : 'edit_expense'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in ExpenseCategory.values)
                  ChoiceChip(
                    avatar: Icon(expenseIcons[c], size: 18),
                    label: Text(context.tr('exp_${c.name}')),
                    selected: _cat == c,
                    onSelected: (_) => setState(() => _cat = c),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            NumberField(controller: _amount, label: context.tr('amount'), suffix: context.tr('sar'), autofocus: widget.expense == null),
            const SizedBox(height: 12),
            TextField(controller: _note, decoration: InputDecoration(labelText: context.tr('note_optional'))),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(context.tr('date')),
              trailing: Text(Fmt.date(_date, context.langCode)),
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 365)));
                if (d != null) setState(() => _date = d);
              },
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                final amount = parseLocalizedNumber(_amount.text);
                if (amount == null || amount <= 0) {
                  showSnack(context, context.tr('err_amount'), error: true);
                  return;
                }
                final e = Expense(
                  id: widget.expense?.id ?? newId(),
                  category: _cat,
                  amount: amount,
                  spentAt: _date,
                  note: _note.text.trim(),
                );
                try {
                  await ref.read(storeProvider.notifier).saveExpense(e);
                  if (context.mounted) Navigator.pop(context);
                } catch (_) {
                  if (context.mounted) showSnack(context, context.tr('err_generic'), error: true);
                }
              },
              child: Text(context.tr('save')),
            ),
            if (widget.expense != null)
              TextButton(
                onPressed: () async {
                  await ref.read(storeProvider.notifier).deleteExpense(widget.expense!.id);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(context.tr('delete'), style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    );
  }
}
