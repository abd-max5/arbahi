import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';
import 'repository.dart';

class LocalRepository implements ArbahiRepository {
  static const _kProducts = 'arbahi.products';
  static const _kSales = 'arbahi.sales';
  static const _kProfile = 'arbahi.profile';

  Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  Future<List<Map<String, dynamic>>> _readList(String key) async {
    final raw = (await _p).getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> v) async =>
      (await _p).setString(key, jsonEncode(v));

  @override
  Future<List<Product>> loadProducts() async =>
      (await _readList(_kProducts)).map(Product.fromJson).toList();

  @override
  Future<void> saveProduct(Product p) async {
    final list = await _readList(_kProducts);
    final i = list.indexWhere((e) => e['id'] == p.id);
    if (i >= 0) {
      list[i] = p.toJson();
    } else {
      list.add(p.toJson());
    }
    await _writeList(_kProducts, list);
  }

  @override
  Future<void> deleteProduct(String id) async {
    final list = await _readList(_kProducts)
      ..removeWhere((e) => e['id'] == id);
    await _writeList(_kProducts, list);
    // مثل قاعدة البيانات: on delete set null
    final sales = await _readList(_kSales);
    for (final s in sales) {
      if (s['product_id'] == id) s['product_id'] = null;
    }
    await _writeList(_kSales, sales);
  }

  @override
  Future<List<SaleEntry>> loadSales() async =>
      (await _readList(_kSales)).map(SaleEntry.fromJson).toList();

  @override
  Future<void> addSale(SaleEntry s) async {
    final list = await _readList(_kSales)..add(s.toJson());
    await _writeList(_kSales, list);
  }

  @override
  Future<void> deleteSale(String id) async {
    final list = await _readList(_kSales)..removeWhere((e) => e['id'] == id);
    await _writeList(_kSales, list);
  }

  @override
  Future<StoreProfile?> loadProfile() async {
    final raw = (await _p).getString(_kProfile);
    return raw == null ? null : StoreProfile.fromJson(jsonDecode(raw));
  }

  @override
  Future<void> saveProfile(StoreProfile p) async =>
      (await _p).setString(_kProfile, jsonEncode(p.toJson()));
}
