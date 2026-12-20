import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../core/dashboard_stats.dart';
import '../core/models.dart';
import '../core/profit_calculator.dart';
import '../data/repository.dart';

enum ProductSort { profitDesc, profitAsc, marginDesc, newest, name }

extension ProductSortLabel on ProductSort {
  String get label => switch (this) {
        ProductSort.profitDesc => 'الأعلى ربحاً',
        ProductSort.profitAsc => 'الأقل ربحاً',
        ProductSort.marginDesc => 'أعلى هامش',
        ProductSort.newest => 'الأحدث',
        ProductSort.name => 'الاسم',
      };
}

class AppState extends ChangeNotifier {
  final ArbahiRepository repo;
  final bool demoMode;
  AppState(this.repo, {required this.demoMode});

  static const _uuid = Uuid();

  bool loading = true;
  String? error;
  List<Product> products = [];
  List<SaleEntry> sales = [];
  StoreProfile? profile;
  ThemeMode themeMode = ThemeMode.light;
  StatsPeriod period = StatsPeriod.month;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final r = await Future.wait([
        repo.loadProducts(),
        repo.loadSales(),
        repo.loadProfile(),
      ]);
      products = r[0] as List<Product>;
      sales = r[1] as List<SaleEntry>;
      profile = r[2] as StoreProfile?;
    } catch (e) {
      error = 'تعذر تحميل البيانات. تحقق من الاتصال.';
    }
    loading = false;
    notifyListeners();
  }

  DashboardStats get stats => DashboardStats.compute(
      products: products, sales: sales, period: period, now: DateTime.now());

  void setPeriod(StatsPeriod p) {
    period = p;
    notifyListeners();
  }

  void toggleTheme() {
    themeMode =
        themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
  }

  Product? productById(String? id) {
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  List<Product> filteredProducts({
    String query = '',
    ProductSort sort = ProductSort.profitDesc,
    bool losingOnly = false,
  }) {
    final q = query.trim().toLowerCase();
    final list = products.where((p) {
      if (losingOnly && p.result.netProfit >= 0) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          (p.sku ?? '').toLowerCase().contains(q) ||
          (p.category ?? '').toLowerCase().contains(q);
    }).toList();
    int cmp(Product a, Product b) => switch (sort) {
          ProductSort.profitDesc =>
            b.result.netProfit.compareTo(a.result.netProfit),
          ProductSort.profitAsc =>
            a.result.netProfit.compareTo(b.result.netProfit),
          ProductSort.marginDesc =>
            b.result.marginPercent.compareTo(a.result.marginPercent),
          ProductSort.newest => b.createdAt.compareTo(a.createdAt),
          ProductSort.name => a.name.compareTo(b.name),
        };
    return list..sort(cmp);
  }

  Future<Product> saveProduct({
    String? id,
    required String name,
    String? sku,
    String? category,
    required ProfitInput costs,
  }) async {
    final now = DateTime.now();
    final existing = productById(id);
    final p = existing != null
        ? existing.copyWith(
            name: name, sku: sku, category: category, costs: costs, updatedAt: now)
        : Product(
            id: _uuid.v4(),
            name: name,
            sku: sku,
            category: category,
            costs: costs,
            createdAt: now,
            updatedAt: now);
    await repo.saveProduct(p);
    if (existing != null) {
      products = [for (final x in products) x.id == p.id ? p : x];
    } else {
      products = [...products, p];
    }
    notifyListeners();
    return p;
  }

  Future<void> deleteProduct(String id) async {
    await repo.deleteProduct(id);
    products = products.where((p) => p.id != id).toList();
    sales = [
      for (final s in sales)
        s.productId == id
            ? SaleEntry.fromJson(s.toJson()..['product_id'] = null)
            : s
    ];
    notifyListeners();
  }

  Future<void> recordSale(Product p, int quantity, DateTime soldAt) async {
    final s = SaleEntry.fromProduct(
        id: _uuid.v4(), product: p, quantity: quantity, soldAt: soldAt);
    await repo.addSale(s);
    sales = [...sales, s];
    notifyListeners();
  }

  Future<void> deleteSale(String id) async {
    await repo.deleteSale(id);
    sales = sales.where((s) => s.id != id).toList();
    notifyListeners();
  }

  Future<void> saveProfile(StoreProfile p) async {
    await repo.saveProfile(p);
    profile = p;
    notifyListeners();
  }

  /// بيانات أمثلة للوضع التجريبي.
  Future<void> seedDemo() async {
    final perfume = await saveProduct(
      name: 'عطر عود فاخر',
      category: 'عطور',
      costs: const ProfitInput(
          sellingPrice: 150,
          productCost: 50,
          shippingCost: 20,
          adCostPerOrder: 15,
          packagingCost: 10),
    );
    final abaya = await saveProduct(
      name: 'عباية كلوش',
      category: 'أزياء',
      costs: const ProfitInput(
          sellingPrice: 289,
          productCost: 120,
          shippingCost: 25,
          packagingCost: 6,
          paymentGatewayPercent: 2.5,
          paymentGatewayFixed: 1,
          platformPercent: 2,
          adCostPerOrder: 35,
          taxPercent: 15,
          priceIncludesTax: true,
          returnRatePercent: 8,
          costPerReturn: 30),
    );
    final watch = await saveProduct(
      name: 'ساعة ذكية',
      category: 'إلكترونيات',
      costs: const ProfitInput(
          sellingPrice: 99,
          productCost: 62,
          shippingCost: 22,
          adCostPerOrder: 18,
          paymentGatewayPercent: 2.5,
          paymentGatewayFixed: 1),
    );
    final now = DateTime.now();
    final plan = [
      [perfume, 0, 4], [abaya, 0, 1], [perfume, 1, 3], [watch, 1, 2],
      [abaya, 2, 2], [perfume, 3, 5], [watch, 4, 3], [perfume, 5, 2],
      [abaya, 6, 3], [perfume, 8, 6], [abaya, 11, 2], [perfume, 15, 4],
      [watch, 18, 4], [abaya, 22, 1], [perfume, 26, 3],
    ];
    for (final e in plan) {
      await recordSale(e[0] as Product, e[2] as int,
          now.subtract(Duration(days: e[1] as int, hours: 2)));
    }
  }
}
