import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/models.dart';
import 'repository.dart';

class SupabaseRepository implements ArbahiRepository {
  final SupabaseClient db;
  SupabaseRepository(this.db);

  String get _uid => db.auth.currentUser!.id;

  @override
  Future<List<Product>> loadProducts() async {
    final rows = await db.from('products').select().order('created_at');
    return rows.map(Product.fromJson).toList();
  }

  @override
  Future<void> saveProduct(Product p) async {
    final row = p.toJson()
      ..remove('updated_at')
      ..['user_id'] = _uid;
    await db.from('products').upsert(row);
  }

  @override
  Future<void> deleteProduct(String id) =>
      db.from('products').delete().eq('id', id);

  @override
  Future<List<SaleEntry>> loadSales() async {
    final rows = await db.from('sales').select().order('sold_at');
    return rows.map(SaleEntry.fromJson).toList();
  }

  @override
  Future<void> addSale(SaleEntry s) =>
      db.from('sales').insert(s.toJson()..['user_id'] = _uid);

  @override
  Future<void> deleteSale(String id) => db.from('sales').delete().eq('id', id);

  @override
  Future<StoreProfile?> loadProfile() async {
    final row =
        await db.from('profiles').select().eq('id', _uid).maybeSingle();
    if (row == null || (row['store_name'] as String? ?? '').isEmpty) {
      return null;
    }
    return StoreProfile.fromJson(row);
  }

  @override
  Future<void> saveProfile(StoreProfile p) =>
      db.from('profiles').upsert({'id': _uid, ...p.toJson()});
}
