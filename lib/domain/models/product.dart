import '../calculator/profit_calculator.dart';

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.input,
    this.sku = '',
    this.category = '',
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String sku;
  final String category;
  final String notes;

  /// كل مدخلات التكلفة والسعر المحفوظة للمنتج.
  final ProfitInput input;
  final DateTime createdAt;
  final DateTime updatedAt;

  ProfitResult get result => ProfitCalculator.calculate(input);

  Product copyWith({
    String? name,
    String? sku,
    String? category,
    String? notes,
    ProfitInput? input,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      category: category ?? this.category,
      notes: notes ?? this.notes,
      input: input ?? this.input,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// تمثيل متوافق مع أعمدة جدول products في Supabase.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sku': sku,
        'category': category,
        'notes': notes,
        'selling_price': input.sellingPrice,
        'product_cost': input.productCost,
        'shipping_cost': input.shippingCost,
        'packaging_cost': input.packagingCost,
        'gateway_percent': input.paymentGatewayPercent,
        'gateway_fixed': input.paymentGatewayFixed,
        'platform_percent': input.platformCommissionPercent,
        'ad_cost': input.adCostPerOrder,
        'vat_rate': input.vatRate,
        'price_includes_vat': input.priceIncludesVat,
        'discount_type': input.discountType.name,
        'discount_value': input.discountValue,
        'return_rate': input.returnRate,
        'cost_per_return': input.costPerReturn,
        'target_margin': input.targetMargin,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  factory Product.fromJson(Map<String, dynamic> j) {
    final name = j['name'] as String? ?? '';
    return Product(
      id: j['id'] as String,
      name: name,
      sku: j['sku'] as String? ?? '',
      category: j['category'] as String? ?? '',
      notes: j['notes'] as String? ?? '',
      input: ProfitInput(
        productName: name,
        sellingPrice: _d(j['selling_price']),
        productCost: _d(j['product_cost']),
        shippingCost: _d(j['shipping_cost']),
        packagingCost: _d(j['packaging_cost']),
        paymentGatewayPercent: _d(j['gateway_percent']),
        paymentGatewayFixed: _d(j['gateway_fixed']),
        platformCommissionPercent: _d(j['platform_percent']),
        adCostPerOrder: _d(j['ad_cost']),
        vatRate: _d(j['vat_rate']),
        priceIncludesVat: j['price_includes_vat'] as bool? ?? true,
        discountType: DiscountType.values.firstWhere(
          (e) => e.name == j['discount_type'],
          orElse: () => DiscountType.none,
        ),
        discountValue: _d(j['discount_value']),
        returnRate: _d(j['return_rate']),
        costPerReturn: _d(j['cost_per_return']),
        targetMargin: j['target_margin'] == null
            ? 0.20
            : _d(j['target_margin']),
      ),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(
        (j['updated_at'] ?? j['created_at']) as String,
      ).toLocal(),
    );
  }
}

double _d(Object? v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

double parseNum(Object? v) => _d(v);
