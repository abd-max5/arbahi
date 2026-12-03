import '../domain/models/expense.dart';
import '../domain/models/product.dart';
import '../domain/models/sale.dart';
import '../domain/models/store_profile.dart';

/// يُرمى عند تجاوز حد منتجات الباقة المجانية (من التطبيق أو من قاعدة البيانات).
class PlanLimitException implements Exception {
  const PlanLimitException();
  @override
  String toString() => 'PlanLimitException';
}

class StoreData {
  const StoreData({
    required this.profile,
    required this.products,
    required this.sales,
    required this.expenses,
  });

  final StoreProfile profile;
  final List<Product> products;
  final List<Sale> sales;
  final List<Expense> expenses;

  StoreData copyWith({
    StoreProfile? profile,
    List<Product>? products,
    List<Sale>? sales,
    List<Expense>? expenses,
  }) =>
      StoreData(
        profile: profile ?? this.profile,
        products: products ?? this.products,
        sales: sales ?? this.sales,
        expenses: expenses ?? this.expenses,
      );

  Map<String, dynamic> toBackupJson() => {
        'format': 'arbahi-backup',
        'version': 1,
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'profile': profile.toLocalJson(),
        'products': products.map((p) => p.toJson()).toList(),
        'sales': sales.map((s) => s.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
      };
}

/// واجهة مصدر البيانات. لها تنفيذان:
///  * [SupabaseRepository]: سحابي، مزامنة لحظية بين الأجهزة.
///  * [LocalRepository]: على الجهاز فقط (الوضع التجريبي).
abstract class ArbahiRepository {
  Future<StoreData> load();

  Future<StoreProfile> saveProfile(StoreProfile profile);

  Future<Product> upsertProduct(Product product, {required bool isNew});
  Future<void> deleteProduct(String id);

  Future<Sale> addSale(Sale sale);
  Future<void> deleteSale(String id);

  Future<Expense> upsertExpense(Expense expense);
  Future<void> deleteExpense(String id);

  /// يُطلق حدثاً عند تغيّر البيانات من جهاز آخر.
  Stream<void> remoteChanges();

  Future<void> dispose();
}
