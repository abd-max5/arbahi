import 'plan.dart';
import 'product.dart';

enum StoreType { fashion, electronics, beauty, food, home, digital, other }

enum StoreSize { starter, growing, established }

/// الملف الشخصي للمتجر + القيم الافتراضية للتكاليف التي تُعبّأ
/// تلقائياً في الحاسبة (لتسريع إضافة المنتج إلى أقل من دقيقة).
class StoreProfile {
  const StoreProfile({
    required this.userId,
    this.fullName = '',
    this.storeName = '',
    this.storeType = StoreType.other,
    this.storeSize = StoreSize.starter,
    this.plan = Plan.free,
    this.planExpiresAt,
    this.onboarded = false,
    this.vatRegistered = true,
    this.defaultGatewayPercent = 0.0275,
    this.defaultGatewayFixed = 1.0,
    this.defaultPlatformPercent = 0,
    this.defaultShipping = 0,
    this.defaultPackaging = 0,
  });

  final String userId;
  final String fullName;
  final String storeName;
  final StoreType storeType;
  final StoreSize storeSize;
  final Plan plan;
  final DateTime? planExpiresAt;
  final bool onboarded;
  final bool vatRegistered;
  final double defaultGatewayPercent;
  final double defaultGatewayFixed;
  final double defaultPlatformPercent;
  final double defaultShipping;
  final double defaultPackaging;

  double get vatRate => vatRegistered ? 0.15 : 0;

  /// الباقة الفعّالة الآن (تعود للمجانية بعد انتهاء الاشتراك).
  Plan effectivePlan(DateTime now) {
    if (plan == Plan.free) return Plan.free;
    if (planExpiresAt != null && planExpiresAt!.isBefore(now)) {
      return Plan.free;
    }
    return plan;
  }

  StoreProfile copyWith({
    String? fullName,
    String? storeName,
    StoreType? storeType,
    StoreSize? storeSize,
    Plan? plan,
    DateTime? planExpiresAt,
    bool? onboarded,
    bool? vatRegistered,
    double? defaultGatewayPercent,
    double? defaultGatewayFixed,
    double? defaultPlatformPercent,
    double? defaultShipping,
    double? defaultPackaging,
  }) {
    return StoreProfile(
      userId: userId,
      fullName: fullName ?? this.fullName,
      storeName: storeName ?? this.storeName,
      storeType: storeType ?? this.storeType,
      storeSize: storeSize ?? this.storeSize,
      plan: plan ?? this.plan,
      planExpiresAt: planExpiresAt ?? this.planExpiresAt,
      onboarded: onboarded ?? this.onboarded,
      vatRegistered: vatRegistered ?? this.vatRegistered,
      defaultGatewayPercent:
          defaultGatewayPercent ?? this.defaultGatewayPercent,
      defaultGatewayFixed: defaultGatewayFixed ?? this.defaultGatewayFixed,
      defaultPlatformPercent:
          defaultPlatformPercent ?? this.defaultPlatformPercent,
      defaultShipping: defaultShipping ?? this.defaultShipping,
      defaultPackaging: defaultPackaging ?? this.defaultPackaging,
    );
  }

  /// الحقول التي يحق للمستخدم تعديلها (الباقة تُكتب من الخادم فقط).
  Map<String, dynamic> toJson() => {
        'id': userId,
        'full_name': fullName,
        'store_name': storeName,
        'store_type': storeType.name,
        'store_size': storeSize.name,
        'onboarded': onboarded,
        'vat_registered': vatRegistered,
        'default_gateway_percent': defaultGatewayPercent,
        'default_gateway_fixed': defaultGatewayFixed,
        'default_platform_percent': defaultPlatformPercent,
        'default_shipping': defaultShipping,
        'default_packaging': defaultPackaging,
      };

  Map<String, dynamic> toLocalJson() => {
        ...toJson(),
        'plan': plan.name,
        'plan_expires_at': planExpiresAt?.toUtc().toIso8601String(),
      };

  factory StoreProfile.fromJson(Map<String, dynamic> j) => StoreProfile(
        userId: j['id'] as String,
        fullName: j['full_name'] as String? ?? '',
        storeName: j['store_name'] as String? ?? '',
        storeType: StoreType.values.firstWhere(
          (e) => e.name == j['store_type'],
          orElse: () => StoreType.other,
        ),
        storeSize: StoreSize.values.firstWhere(
          (e) => e.name == j['store_size'],
          orElse: () => StoreSize.starter,
        ),
        plan: Plan.values.firstWhere(
          (e) => e.name == j['plan'],
          orElse: () => Plan.free,
        ),
        planExpiresAt: j['plan_expires_at'] == null
            ? null
            : DateTime.parse(j['plan_expires_at'] as String).toLocal(),
        onboarded: j['onboarded'] as bool? ?? false,
        vatRegistered: j['vat_registered'] as bool? ?? true,
        defaultGatewayPercent: j['default_gateway_percent'] == null
            ? 0.0275
            : parseNum(j['default_gateway_percent']),
        defaultGatewayFixed: j['default_gateway_fixed'] == null
            ? 1.0
            : parseNum(j['default_gateway_fixed']),
        defaultPlatformPercent: parseNum(j['default_platform_percent']),
        defaultShipping: parseNum(j['default_shipping']),
        defaultPackaging: parseNum(j['default_packaging']),
      );
}
