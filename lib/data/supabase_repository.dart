import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/expense.dart';
import '../domain/models/product.dart';
import '../domain/models/sale.dart';
import '../domain/models/store_profile.dart';
import 'repository.dart';

/// مصدر بيانات سحابي على Supabase. الأمان مفروض في قاعدة البيانات عبر RLS،
/// لذلك لا يرسل التطبيق user_id في الإدخال (القيمة الافتراضية auth.uid()).
class SupabaseRepository implements ArbahiRepository {
  SupabaseRepository(this._db, this.userId);

  final SupabaseClient _db;
  final String userId;
  RealtimeChannel? _channel;
  final _changes = StreamController<void>.broadcast();

  @override
  Future<StoreData> load() async {
    final results = await Future.wait([
      _db.from('profiles').select().eq('id', userId).maybeSingle(),
      _db.from('products').select().order('updated_at', ascending: false),
      _db
          .from('sales')
          .select()
          .order('sold_at', ascending: false)
          .limit(20000),
      _db
          .from('expenses')
          .select()
          .order('spent_at', ascending: false)
          .limit(20000),
    ]);
    final profileRow = results[0] as Map<String, dynamic>?;
    return StoreData(
      profile: profileRow == null
          ? StoreProfile(userId: userId)
          : StoreProfile.fromJson(profileRow),
      products: (results[1] as List)
          .cast<Map<String, dynamic>>()
          .map(Product.fromJson)
          .toList(),
      sales: (results[2] as List)
          .cast<Map<String, dynamic>>()
          .map(Sale.fromJson)
          .toList(),
      expenses: (results[3] as List)
          .cast<Map<String, dynamic>>()
          .map(Expense.fromJson)
          .toList(),
    );
  }

  @override
  Future<StoreProfile> saveProfile(StoreProfile profile) async {
    final row = await _db
        .from('profiles')
        .upsert(profile.toJson())
        .select()
        .single();
    return StoreProfile.fromJson(row);
  }

  @override
  Future<Product> upsertProduct(Product product, {required bool isNew}) async {
    final data = product.toJson()
      ..remove('created_at')
      ..remove('updated_at');
    try {
      final row = isNew
          ? await _db.from('products').insert(data).select().single()
          : await _db
              .from('products')
              .update(data)
              .eq('id', product.id)
              .select()
              .single();
      return Product.fromJson(row);
    } on PostgrestException catch (e) {
      if (e.message.contains('FREE_PLAN_PRODUCT_LIMIT')) {
        throw const PlanLimitException();
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteProduct(String id) =>
      _db.from('products').delete().eq('id', id);

  @override
  Future<Sale> addSale(Sale sale) async {
    final row =
        await _db.from('sales').insert(sale.toJson()).select().single();
    return Sale.fromJson(row);
  }

  @override
  Future<void> deleteSale(String id) => _db.from('sales').delete().eq('id', id);

  @override
  Future<Expense> upsertExpense(Expense expense) async {
    final row = await _db
        .from('expenses')
        .upsert(expense.toJson())
        .select()
        .single();
    return Expense.fromJson(row);
  }

  @override
  Future<void> deleteExpense(String id) =>
      _db.from('expenses').delete().eq('id', id);

  @override
  Stream<void> remoteChanges() {
    _channel ??= () {
      final ch = _db.channel('arbahi-$userId');
      for (final table in ['products', 'sales', 'expenses', 'profiles']) {
        ch.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: table == 'profiles' ? 'id' : 'user_id',
            value: userId,
          ),
          callback: (_) => _changes.add(null),
        );
      }
      return ch..subscribe();
    }();
    return _changes.stream;
  }

  @override
  Future<void> dispose() async {
    if (_channel != null) await _db.removeChannel(_channel!);
    await _changes.close();
  }
}
