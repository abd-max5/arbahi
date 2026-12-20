import 'profit_calculator.dart';

class Product {
  final String id;
  final String name;
  final String? sku;
  final String? category;
  final ProfitInput costs;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.name,
    this.sku,
    this.category,
    required this.costs,
    required this.createdAt,
    required this.updatedAt,
  });

  ProfitResult get result => ProfitCalculator.calculate(costs);

  Product copyWith({
    String? name,
    String? sku,
    String? category,
    ProfitInput? costs,
    DateTime? updatedAt,
  }) =>
      Product(
        id: id,
        name: name ?? this.name,
        sku: sku ?? this.sku,
        category: category ?? this.category,
        costs: costs ?? this.costs,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sku': sku,
        'category': category,
        ...costs.toJson(),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'] as String,
        name: j['name'] as String,
        sku: j['sku'] as String?,
        category: j['category'] as String?,
        costs: ProfitInput.fromJson(j),
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(
            (j['updated_at'] ?? j['created_at']) as String),
      );
}

/// عملية بيع مسجلة. تُحفظ أرقام الوحدة وقت البيع (لقطة) حتى لا تتغير
/// التقارير القديمة إذا عدّل المستخدم تكاليف المنتج لاحقاً.
class SaleEntry {
  final String id;
  final String? productId;
  final String productName;
  final int quantity;
  final double unitPrice; // السعر الفعلي بعد الخصم وشامل الضريبة إن وجدت
  final double unitTax;
  final double unitTotalCost;
  final double unitNetProfit;
  final DateTime soldAt;

  const SaleEntry({
    required this.id,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.unitTax,
    required this.unitTotalCost,
    required this.unitNetProfit,
    required this.soldAt,
  });

  factory SaleEntry.fromProduct({
    required String id,
    required Product product,
    required int quantity,
    required DateTime soldAt,
  }) {
    final r = product.result;
    return SaleEntry(
      id: id,
      productId: product.id,
      productName: product.name,
      quantity: quantity,
      unitPrice: r.effectivePrice,
      unitTax: r.taxAmount,
      unitTotalCost: r.totalCost,
      unitNetProfit: r.netProfit,
      soldAt: soldAt,
    );
  }

  double get revenue => unitPrice * quantity;
  double get tax => unitTax * quantity;
  double get cost => unitTotalCost * quantity;
  double get netProfit => unitNetProfit * quantity;

  Map<String, dynamic> toJson() => {
        'id': id,
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'unit_price': unitPrice,
        'unit_tax': unitTax,
        'unit_total_cost': unitTotalCost,
        'unit_net_profit': unitNetProfit,
        'sold_at': soldAt.toIso8601String(),
      };

  factory SaleEntry.fromJson(Map<String, dynamic> j) {
    double d(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return SaleEntry(
      id: j['id'] as String,
      productId: j['product_id'] as String?,
      productName: j['product_name'] as String,
      quantity: (j['quantity'] as num).toInt(),
      unitPrice: d('unit_price'),
      unitTax: d('unit_tax'),
      unitTotalCost: d('unit_total_cost'),
      unitNetProfit: d('unit_net_profit'),
      soldAt: DateTime.parse(j['sold_at'] as String),
    );
  }
}

class StoreProfile {
  final String storeName;
  final String? storeType;
  final String? storeSize;
  const StoreProfile({required this.storeName, this.storeType, this.storeSize});

  Map<String, dynamic> toJson() => {
        'store_name': storeName,
        'store_type': storeType,
        'store_size': storeSize,
      };
  factory StoreProfile.fromJson(Map<String, dynamic> j) => StoreProfile(
        storeName: (j['store_name'] as String?) ?? '',
        storeType: j['store_type'] as String?,
        storeSize: j['store_size'] as String?,
      );
}
