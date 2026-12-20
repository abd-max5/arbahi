import '../core/models.dart';

/// طبقة البيانات. لها تنفيذان: محلي (تجريبي) و Supabase (للإنتاج).
abstract class ArbahiRepository {
  Future<List<Product>> loadProducts();
  Future<void> saveProduct(Product p);
  Future<void> deleteProduct(String id);

  Future<List<SaleEntry>> loadSales();
  Future<void> addSale(SaleEntry s);
  Future<void> deleteSale(String id);

  Future<StoreProfile?> loadProfile();
  Future<void> saveProfile(StoreProfile p);
}
