import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/expense.dart';
import '../domain/models/product.dart';
import '../domain/models/sale.dart';
import '../domain/models/store_profile.dart';
import 'repository.dart';

/// تخزين محلي بصيغة JSON لكل مستخدم (الوضع التجريبي / بدون Supabase).
class LocalRepository implements ArbahiRepository {
  LocalRepository(this._prefs, this.userId);

  final SharedPreferences _prefs;
  final String userId;

  String _k(String name) => 'arbahi.$userId.$name';

  List<Map<String, dynamic>> _readList(String name) {
    final raw = _prefs.getString(_k(name));
    if (raw == null) return [];
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  Future<void> _writeList(String name, List<Map<String, dynamic>> items) =>
      _prefs.setString(_k(name), jsonEncode(items));

  @override
  Future<StoreData> load() async {
    final rawProfile = _prefs.getString(_k('profile'));
    final profile = rawProfile == null
        ? StoreProfile(userId: userId)
        : StoreProfile.fromJson(jsonDecode(rawProfile) as Map<String, dynamic>);
    return StoreData(
      profile: profile,
      products: _readList('products').map(Product.fromJson).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
      sales: _readList('sales').map(Sale.fromJson).toList()
        ..sort((a, b) => b.soldAt.compareTo(a.soldAt)),
      expenses: _readList('expenses').map(Expense.fromJson).toList()
        ..sort((a, b) => b.spentAt.compareTo(a.spentAt)),
    );
  }

  @override
  Future<StoreProfile> saveProfile(StoreProfile profile) async {
    await _prefs.setString(_k('profile'), jsonEncode(profile.toLocalJson()));
    return profile;
  }

  @override
  Future<Product> upsertProduct(Product product, {required bool isNew}) async {
    final list = _readList('products')
      ..removeWhere((j) => j['id'] == product.id)
      ..add(product.toJson());
    await _writeList('products', list);
    return product;
  }

  @override
  Future<void> deleteProduct(String id) async {
    await _writeList(
      'products',
      _readList('products')..removeWhere((j) => j['id'] == id),
    );
    // مطابقة لسلوك قاعدة البيانات: on delete set null
    final sales = _readList('sales');
    for (final s in sales) {
      if (s['product_id'] == id) s['product_id'] = null;
    }
    await _writeList('sales', sales);
  }

  @override
  Future<Sale> addSale(Sale sale) async {
    await _writeList('sales', _readList('sales')..add(sale.toJson()));
    return sale;
  }

  @override
  Future<void> deleteSale(String id) async => _writeList(
        'sales',
        _readList('sales')..removeWhere((j) => j['id'] == id),
      );

  @override
  Future<Expense> upsertExpense(Expense expense) async {
    final list = _readList('expenses')
      ..removeWhere((j) => j['id'] == expense.id)
      ..add(expense.toJson());
    await _writeList('expenses', list);
    return expense;
  }

  @override
  Future<void> deleteExpense(String id) async => _writeList(
        'expenses',
        _readList('expenses')..removeWhere((j) => j['id'] == id),
      );

  @override
  Stream<void> remoteChanges() => const Stream.empty();

  @override
  Future<void> dispose() async {}

  /// حذف كل بيانات المستخدم المحلية.
  Future<void> wipe() async {
    for (final n in ['profile', 'products', 'sales', 'expenses']) {
      await _prefs.remove(_k(n));
    }
  }
}
