import 'product.dart';
import 'sale.dart';

enum ExpenseCategory {
  marketing,
  shipping,
  storage,
  packaging,
  subscriptions,
  salaries,
  operations,
  platformFees,
}

class Expense {
  const Expense({
    required this.id,
    required this.category,
    required this.amount,
    required this.spentAt,
    this.note = '',
  });

  final String id;
  final ExpenseCategory category;
  final double amount;
  final DateTime spentAt;
  final String note;

  Expense copyWith({
    ExpenseCategory? category,
    double? amount,
    DateTime? spentAt,
    String? note,
  }) =>
      Expense(
        id: id,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        spentAt: spentAt ?? this.spentAt,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.name,
        'amount': amount,
        'spent_at': dateOnly(spentAt),
        'note': note,
      };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String,
        category: ExpenseCategory.values.firstWhere(
          (c) => c.name == j['category'],
          orElse: () => ExpenseCategory.operations,
        ),
        amount: parseNum(j['amount']),
        spentAt: DateTime.parse(j['spent_at'] as String),
        note: j['note'] as String? ?? '',
      );
}
