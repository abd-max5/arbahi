enum Plan { free, pro, business }

enum Feature {
  unlimitedProducts,
  advancedReports,
  productComparison,
  expenseAnalysis,
  exportReports,
  aiAssistant,
  advancedAnalytics,
}

/// صلاحيات كل باقة. المصدر الوحيد للحقيقة في التطبيق،
/// ويُطابَق في الخادم عبر دالة enforce_product_limit في قاعدة البيانات.
class Entitlements {
  const Entitlements._(this.plan);
  factory Entitlements.of(Plan plan) => Entitlements._(plan);

  final Plan plan;

  static const int freeProductLimit = 3;

  static const Map<Plan, double> monthlyPriceSar = {
    Plan.free: 0,
    Plan.pro: 29,
    Plan.business: 59,
  };

  /// معرّفات الاشتراكات في App Store / Google Play.
  static const Map<Plan, String> storeProductIds = {
    Plan.pro: 'arbahi_pro_monthly',
    Plan.business: 'arbahi_business_monthly',
  };

  int? get maxProducts => plan == Plan.free ? freeProductLimit : null;

  bool canAddProduct(int currentCount) =>
      maxProducts == null || currentCount < maxProducts!;

  bool has(Feature f) {
    switch (f) {
      case Feature.unlimitedProducts:
      case Feature.advancedReports:
      case Feature.productComparison:
      case Feature.expenseAnalysis:
      case Feature.exportReports:
        return plan != Plan.free;
      case Feature.aiAssistant:
      case Feature.advancedAnalytics:
        return plan == Plan.business;
    }
  }

  /// أقل باقة تفتح الميزة.
  static Plan requiredPlanFor(Feature f) {
    for (final p in Plan.values) {
      if (Entitlements.of(p).has(f)) return p;
    }
    return Plan.business;
  }
}
