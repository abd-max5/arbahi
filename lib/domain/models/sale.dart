import 'product.dart';

/// طلب/عملية بيع مسجّلة. تحفظ لقطة من الإيراد والتكلفة وقت البيع
/// حتى لا يتغير التاريخ المالي إذا عُدِّلت تكاليف المنتج لاحقاً.
class Sale {
  const Sale({
    required this.id,
    required this.productId,
    required this.productName,
    required this.soldAt,
    required this.quantity,
    required this.unitNetRevenue,
    required this.unitCost,
    required this.unitCustomerPays,
  });

  final String id;
  final String? productId;
  final String productName;
  final DateTime soldAt;
  final int quantity;

  /// صافي الإيراد للوحدة (بدون ضريبة القيمة المضافة).
  final double unitNetRevenue;

  /// إجمالي تكلفة الوحدة وقت البيع.
  final double unitCost;

  /// المبلغ المدفوع من العميل للوحدة (شامل الضريبة).
  final double unitCustomerPays;

  double get revenue => unitNetRevenue * quantity;
  double get cost => unitCost * quantity;
  double get profit => revenue - cost;
  double get grossCollected => unitCustomerPays * quantity;
  double get vat => grossCollected - revenue;

  factory Sale.fromProduct({
    required String id,
    required Product product,
    required int quantity,
    required DateTime soldAt,
  }) {
    final r = product.result;
    return Sale(
      id: id,
      productId: product.id,
      productName: product.name,
      soldAt: soldAt,
      quantity: quantity,
      unitNetRevenue: r.netRevenue,
      unitCost: r.totalCost,
      unitCustomerPays: r.customerPays,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'product_id': productId,
        'product_name': productName,
        'sold_at': _dateOnly(soldAt),
        'quantity': quantity,
        'unit_net_revenue': unitNetRevenue,
        'unit_cost': unitCost,
        'unit_customer_pays': unitCustomerPays,
      };

  factory Sale.fromJson(Map<String, dynamic> j) => Sale(
        id: j['id'] as String,
        productId: j['product_id'] as String?,
        productName: j['product_name'] as String? ?? '',
        soldAt: DateTime.parse(j['sold_at'] as String),
        quantity: (j['quantity'] as num).toInt(),
        unitNetRevenue: parseNum(j['unit_net_revenue']),
        unitCost: parseNum(j['unit_cost']),
        unitCustomerPays: parseNum(j['unit_customer_pays']),
      );
}

String _dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String dateOnly(DateTime d) => _dateOnly(d);
