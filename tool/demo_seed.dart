// ignore_for_file: avoid_print
// يولّد بيانات متجر تجريبي (للعرض ولقطات الشاشة) بصيغة الوضع المحلي.
// الاستخدام: dart run tool/demo_seed.dart <userId>  > seed.json
import 'dart:convert';
import 'dart:math';

import 'package:arbahi/domain/calculator/profit_calculator.dart';
import 'package:arbahi/domain/models/expense.dart';
import 'package:arbahi/domain/models/plan.dart';
import 'package:arbahi/domain/models/product.dart';
import 'package:arbahi/domain/models/sale.dart';
import 'package:arbahi/domain/models/store_profile.dart';

void main(List<String> args) {
  final uid = args.isEmpty ? 'demo' : args.first;
  final now = DateTime.now();
  final rnd = Random(7);
  ProfitInput base(double price, double cost, double ship, {double ads = 0, double platform = 0, double ret = 0}) => ProfitInput(
        sellingPrice: price, productCost: cost, shippingCost: ship, packagingCost: 3,
        paymentGatewayPercent: 0.0275, paymentGatewayFixed: 1, platformCommissionPercent: platform,
        adCostPerOrder: ads, vatRate: 0.15, returnRate: ret, costPerReturn: 25,
      );
  final specs = <(String, ProfitInput, int)>[
    ('عطر عود ملكي 100مل', base(289, 95, 22, ads: 28, ret: 0.03), 3),
    ('بخور كمبودي فاخر', base(149, 48, 18, ads: 15), 4),
    ('مبخرة كهربائية', base(199, 82, 25, ads: 30, ret: 0.06), 2),
    ('دهن عود 3 تولة', base(450, 210, 22, ads: 45), 1),
    ('معطر مفارش', base(59, 24, 22, ads: 12, platform: 0.05, ret: 0.04), 3),
    ('طقم هدايا رمضان', base(239, 120, 30, ads: 40, ret: 0.05), 1),
  ];
  final products = <Product>[];
  for (var i = 0; i < specs.length; i++) {
    final s = specs[i];
    products.add(Product(id: 'p$i', name: s.$1, input: s.$2.copyWith(productName: s.$1),
        createdAt: now.subtract(Duration(days: 60 - i)), updatedAt: now.subtract(Duration(days: 10 - i))));
  }
  final sales = <Sale>[];
  var n = 0;
  for (var d = 59; d >= 0; d--) {
    final day = DateTime(now.year, now.month, now.day - d);
    for (var i = 0; i < products.length; i++) {
      final weight = specs[i].$3;
      final q = rnd.nextInt(weight + 2) - 1 + (d < 30 ? 1 : 0);
      if (q > 0) sales.add(Sale.fromProduct(id: 's${n++}', product: products[i], quantity: q, soldAt: day));
    }
  }
  final expenses = <Expense>[];
  for (var m = 0; m < 2; m++) {
    final mo = DateTime(now.year, now.month - m, 1);
    expenses.addAll([
      Expense(id: 'e${m}a', category: ExpenseCategory.marketing, amount: 1800, spentAt: mo.add(const Duration(days: 2)), note: 'حملة سناب شات'),
      Expense(id: 'e${m}b', category: ExpenseCategory.subscriptions, amount: 299, spentAt: mo.add(const Duration(days: 1)), note: 'اشتراك المنصة'),
      Expense(id: 'e${m}c', category: ExpenseCategory.storage, amount: 650, spentAt: mo.add(const Duration(days: 5))),
      Expense(id: 'e${m}d', category: ExpenseCategory.salaries, amount: 2500, spentAt: mo.add(const Duration(days: 0))),
      Expense(id: 'e${m}e', category: ExpenseCategory.packaging, amount: 420, spentAt: mo.add(const Duration(days: 8))),
    ]);
  }
  final profile = StoreProfile(userId: uid, fullName: 'سارة العتيبي', storeName: 'متجر عبق', storeType: StoreType.beauty,
      storeSize: StoreSize.growing, plan: Plan.business, planExpiresAt: now.add(const Duration(days: 20)), onboarded: true);
  print(jsonEncode({
    'profile': profile.toLocalJson(),
    'products': products.map((p) => p.toJson()).toList(),
    'sales': sales.map((s) => s.toJson()).toList(),
    'expenses': expenses.where((e) => !e.spentAt.isAfter(now)).map((e) => e.toJson()).toList(),
  }));
}
