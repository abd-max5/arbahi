import 'package:arbahi/core/dashboard_stats.dart';
import 'package:arbahi/core/models.dart';
import 'package:arbahi/core/profit_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 20, 15);
  final t0 = DateTime(2026, 1, 1);
  final winner = Product(
    id: 'p1', name: 'عطر', createdAt: t0, updatedAt: t0,
    costs: const ProfitInput(sellingPrice: 150, productCost: 50, shippingCost: 20,
        adCostPerOrder: 15, packagingCost: 10),
  );
  final loser = Product(
    id: 'p2', name: 'ساعة', createdAt: t0, updatedAt: t0,
    costs: const ProfitInput(sellingPrice: 60, productCost: 40, shippingCost: 25,
        adCostPerOrder: 10),
  );
  final taxed = Product(
    id: 'p3', name: 'كريم', createdAt: t0, updatedAt: t0,
    costs: const ProfitInput(sellingPrice: 115, productCost: 50, taxPercent: 15,
        priceIncludesTax: true),
  );

  final sales = [
    SaleEntry.fromProduct(id: 's1', product: winner, quantity: 3, soldAt: DateTime(2026, 12, 20, 10)),
    SaleEntry.fromProduct(id: 's2', product: loser, quantity: 2, soldAt: DateTime(2026, 12, 18)),
    SaleEntry.fromProduct(id: 's3', product: taxed, quantity: 1, soldAt: DateTime(2026, 12, 1)),
    SaleEntry.fromProduct(id: 's4', product: winner, quantity: 10, soldAt: DateTime(2025, 6, 1)),
  ];

  test('اليوم: 3 طلبات عطر', () {
    final s = DashboardStats.compute(
        products: [winner, loser, taxed], sales: sales, period: StatsPeriod.today, now: now);
    expect(s.totalOrders, 3);
    expect(s.totalSales, 450);
    expect(s.netProfit, 165);
    expect(s.totalCosts, 285);
    expect(s.marginPercent, 36.67);
    expect(s.daily.length, 1);
  });

  test('7 أيام: يشمل الخاسر', () {
    final s = DashboardStats.compute(
        products: [winner, loser, taxed], sales: sales, period: StatsPeriod.week, now: now);
    expect(s.totalOrders, 5);
    expect(s.totalSales, 570);
    expect(s.netProfit, 135); // 165 − 30
    expect(s.daily.length, 7);
    expect(s.daily.last.profit, 165);
    expect(s.topProducts.single.name, 'عطر');
  });

  test('30 يوماً مع الضريبة: التكاليف تشمل الضريبة والهامش من صافي الإيراد', () {
    final s = DashboardStats.compute(
        products: [winner, loser, taxed], sales: sales, period: StatsPeriod.month, now: now);
    expect(s.totalSales, 685);
    expect(s.totalTax, 15);
    expect(s.netProfit, 185);
    expect(s.totalCosts, 500);
    expect(s.marginPercent, ProfitCalculator.round2(185 / 670 * 100));
    expect(s.topProducts.map((p) => p.name), ['عطر', 'كريم']);
  });

  test('الكل + المنتجات الخاسرة + عدد المنتجات', () {
    final s = DashboardStats.compute(
        products: [winner, loser, taxed], sales: sales, period: StatsPeriod.all, now: now);
    expect(s.totalOrders, 16);
    expect(s.netProfit, 735);
    expect(s.productCount, 3);
    expect(s.losingProducts.map((p) => p.name), ['ساعة']);
    expect(s.daily.length, 90);
  });

  test('بلا مبيعات', () {
    final s = DashboardStats.compute(
        products: const [], sales: const [], period: StatsPeriod.all, now: now);
    expect(s.totalSales, 0);
    expect(s.marginPercent, 0);
    expect(s.daily, isEmpty);
  });

  test('لقطة البيع لا تتغير بتعديل المنتج', () {
    final sale = SaleEntry.fromProduct(id: 'x', product: winner, quantity: 1, soldAt: now);
    final edited = winner.copyWith(costs: winner.costs.copyWith(productCost: 100));
    expect(edited.result.netProfit, 5);
    expect(SaleEntry.fromJson(sale.toJson()).netProfit, 55);
  });
}
