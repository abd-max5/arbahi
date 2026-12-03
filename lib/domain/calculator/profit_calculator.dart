/// محرك حساب الأرباح في "أرباحي".
///
/// كل القيم النقدية بالريال السعودي لكل وحدة (طلب واحد) ما لم يُذكر غير ذلك.
/// النسب المئوية تُمرَّر كنسبة عشرية (0.15 = 15%).
///
/// النموذج المحاسبي:
///   السعر بعد الخصم (paid)        = سعر البيع − الخصم
///   ما يدفعه العميل (customerPays) = paid  (إن كان السعر شاملاً الضريبة)
///                                    paid × (1 + VAT) (إن لم يكن شاملاً)
///   صافي الإيراد (netRevenue)     = ما يدفعه العميل بعد استبعاد ضريبة القيمة المضافة
///   رسوم بوابة الدفع               = customerPays × نسبة البوابة + رسم ثابت
///   عمولة المنصة                   = customerPays × نسبة المنصة
///   تكلفة المرتجعات لكل طلب        = نسبة المرتجعات × تكلفة المرتجع الواحد
///   إجمالي التكلفة                 = الشراء + الشحن + التغليف + الإعلان
///                                    + المرتجعات + رسوم البوابة + عمولة المنصة
///   صافي الربح                     = صافي الإيراد − إجمالي التكلفة
///
/// الضريبة لا تُعدّ تكلفة لأنها تُحصَّل من العميل وتُورَّد للزكاة والضريبة.
library;

import 'dart:math' as math;

enum DiscountType { none, percent, fixed }

/// التصنيف النهائي للمنتج.
enum ProfitVerdict { excellent, good, weak, breakEven, loss }

class ProfitInput {
  const ProfitInput({
    this.productName = '',
    required this.sellingPrice,
    this.productCost = 0,
    this.shippingCost = 0,
    this.packagingCost = 0,
    this.paymentGatewayPercent = 0,
    this.paymentGatewayFixed = 0,
    this.platformCommissionPercent = 0,
    this.adCostPerOrder = 0,
    this.vatRate = 0,
    this.priceIncludesVat = true,
    this.discountType = DiscountType.none,
    this.discountValue = 0,
    this.returnRate = 0,
    this.costPerReturn = 0,
    this.monthlyFixedCosts = 0,
    this.targetMargin = 0.20,
  });

  final String productName;
  final double sellingPrice;
  final double productCost;
  final double shippingCost;
  final double packagingCost;

  /// نسبة عمولة بوابة الدفع (مثلاً 0.0275 لـ 2.75%).
  final double paymentGatewayPercent;

  /// الرسم الثابت لكل عملية في بوابة الدفع (مثلاً 1 ريال).
  final double paymentGatewayFixed;
  final double platformCommissionPercent;
  final double adCostPerOrder;

  /// نسبة ضريبة القيمة المضافة (0.15 في السعودية، أو 0 لغير المسجّل).
  final double vatRate;

  /// هل سعر البيع المُدخل شامل للضريبة؟ (الشائع في المتاجر السعودية: نعم)
  final bool priceIncludesVat;
  final DiscountType discountType;

  /// قيمة الخصم: نسبة عشرية إن كان percent، أو مبلغ بالريال إن كان fixed.
  final double discountValue;

  /// نسبة الطلبات المرتجعة (0.05 = 5%).
  final double returnRate;

  /// تكلفة المرتجع الواحد: شحن الإرجاع + المعالجة + أي تلف غير قابل للاسترداد.
  final double costPerReturn;

  /// تكاليف ثابتة شهرية تُستخدم لحساب نقطة التعادل بعدد الوحدات.
  final double monthlyFixedCosts;

  /// هامش الربح المستهدف لحساب السعر المقترح.
  final double targetMargin;

  ProfitInput copyWith({
    String? productName,
    double? sellingPrice,
    double? productCost,
    double? shippingCost,
    double? packagingCost,
    double? paymentGatewayPercent,
    double? paymentGatewayFixed,
    double? platformCommissionPercent,
    double? adCostPerOrder,
    double? vatRate,
    bool? priceIncludesVat,
    DiscountType? discountType,
    double? discountValue,
    double? returnRate,
    double? costPerReturn,
    double? monthlyFixedCosts,
    double? targetMargin,
  }) {
    return ProfitInput(
      productName: productName ?? this.productName,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      productCost: productCost ?? this.productCost,
      shippingCost: shippingCost ?? this.shippingCost,
      packagingCost: packagingCost ?? this.packagingCost,
      paymentGatewayPercent:
          paymentGatewayPercent ?? this.paymentGatewayPercent,
      paymentGatewayFixed: paymentGatewayFixed ?? this.paymentGatewayFixed,
      platformCommissionPercent:
          platformCommissionPercent ?? this.platformCommissionPercent,
      adCostPerOrder: adCostPerOrder ?? this.adCostPerOrder,
      vatRate: vatRate ?? this.vatRate,
      priceIncludesVat: priceIncludesVat ?? this.priceIncludesVat,
      discountType: discountType ?? this.discountType,
      discountValue: discountValue ?? this.discountValue,
      returnRate: returnRate ?? this.returnRate,
      costPerReturn: costPerReturn ?? this.costPerReturn,
      monthlyFixedCosts: monthlyFixedCosts ?? this.monthlyFixedCosts,
      targetMargin: targetMargin ?? this.targetMargin,
    );
  }

  /// قائمة بأخطاء الإدخال (فارغة إن كانت المدخلات صالحة).
  List<InputError> validate() {
    final errors = <InputError>[];
    void nonNegative(double v, InputField f) {
      if (v.isNaN || v.isInfinite || v < 0) errors.add(InputError(f));
    }

    void ratio(double v, InputField f) {
      if (v.isNaN || v < 0 || v >= 1) errors.add(InputError(f));
    }

    if (sellingPrice.isNaN || sellingPrice <= 0) {
      errors.add(const InputError(InputField.sellingPrice));
    }
    nonNegative(productCost, InputField.productCost);
    nonNegative(shippingCost, InputField.shippingCost);
    nonNegative(packagingCost, InputField.packagingCost);
    ratio(paymentGatewayPercent, InputField.paymentGatewayPercent);
    nonNegative(paymentGatewayFixed, InputField.paymentGatewayFixed);
    ratio(platformCommissionPercent, InputField.platformCommissionPercent);
    nonNegative(adCostPerOrder, InputField.adCostPerOrder);
    ratio(vatRate, InputField.vatRate);
    ratio(returnRate, InputField.returnRate);
    nonNegative(costPerReturn, InputField.costPerReturn);
    nonNegative(monthlyFixedCosts, InputField.monthlyFixedCosts);
    switch (discountType) {
      case DiscountType.none:
        break;
      case DiscountType.percent:
        ratio(discountValue, InputField.discount);
      case DiscountType.fixed:
        if (discountValue < 0 || discountValue >= sellingPrice) {
          errors.add(const InputError(InputField.discount));
        }
    }
    if (targetMargin < 0 || targetMargin >= 1) {
      errors.add(const InputError(InputField.targetMargin));
    }
    return errors;
  }
}

enum InputField {
  sellingPrice,
  productCost,
  shippingCost,
  packagingCost,
  paymentGatewayPercent,
  paymentGatewayFixed,
  platformCommissionPercent,
  adCostPerOrder,
  vatRate,
  discount,
  returnRate,
  costPerReturn,
  monthlyFixedCosts,
  targetMargin,
}

class InputError {
  const InputError(this.field);
  final InputField field;
  @override
  String toString() => 'InputError(${field.name})';
}

class CostBreakdown {
  const CostBreakdown({
    required this.productCost,
    required this.shipping,
    required this.packaging,
    required this.paymentGateway,
    required this.platformCommission,
    required this.ads,
    required this.returns,
  });

  final double productCost;
  final double shipping;
  final double packaging;
  final double paymentGateway;
  final double platformCommission;
  final double ads;
  final double returns;

  double get total =>
      productCost +
      shipping +
      packaging +
      paymentGateway +
      platformCommission +
      ads +
      returns;

  Map<String, double> toMap() => {
        'productCost': productCost,
        'shipping': shipping,
        'packaging': packaging,
        'paymentGateway': paymentGateway,
        'platformCommission': platformCommission,
        'ads': ads,
        'returns': returns,
      };
}

class ProfitResult {
  const ProfitResult({
    required this.input,
    required this.discountAmount,
    required this.priceAfterDiscount,
    required this.customerPays,
    required this.vatAmount,
    required this.netRevenue,
    required this.costs,
    required this.netProfit,
    required this.profitMargin,
    required this.returnOnCost,
    required this.minimumSellingPrice,
    required this.suggestedPrice,
    required this.breakEvenUnits,
    required this.maxAdCostPerOrder,
    required this.verdict,
  });

  final ProfitInput input;
  final double discountAmount;

  /// السعر بعد الخصم كما أُدخل (بنفس أساس الضريبة الخاص بسعر البيع).
  final double priceAfterDiscount;

  /// المبلغ الذي يدفعه العميل فعلياً (شامل الضريبة).
  final double customerPays;
  final double vatAmount;

  /// الإيراد الصافي للمتجر بعد استبعاد الضريبة.
  final double netRevenue;
  final CostBreakdown costs;
  double get totalCost => costs.total;
  final double netProfit;

  /// صافي الربح ÷ صافي الإيراد. null إن كان الإيراد صفراً.
  final double? profitMargin;

  /// صافي الربح ÷ إجمالي التكلفة (العائد على التكلفة). null إن كانت التكلفة صفراً.
  final double? returnOnCost;

  /// أقل سعر بيع (بنفس أساس الإدخال) يحقق ربحاً = صفر.
  /// null إذا كانت النسب المئوية تستهلك كامل الإيراد (لا يمكن التعادل بأي سعر).
  final double? minimumSellingPrice;

  /// السعر المقترح لتحقيق الهامش المستهدف. null إن تعذر تحقيقه.
  final double? suggestedPrice;

  /// عدد الوحدات الشهرية اللازمة لتغطية التكاليف الثابتة.
  /// 0 إن لم تكن هناك تكاليف ثابتة، null إن كان المنتج خاسراً (لا يتعادل أبداً).
  final int? breakEvenUnits;

  /// أقصى تكلفة إعلان لكل طلب قبل أن يبدأ المنتج بالخسارة.
  final double maxAdCostPerOrder;
  final ProfitVerdict verdict;

  bool get isProfitable => netProfit > ProfitCalculator.epsilon;
}

class ProfitCalculator {
  const ProfitCalculator._();

  static const double epsilon = 0.005; // نصف هللة

  static const double excellentMargin = 0.25;
  static const double goodMargin = 0.10;

  static ProfitResult calculate(ProfitInput i) {
    final errors = i.validate();
    if (errors.isNotEmpty) {
      throw ArgumentError('Invalid profit input: $errors');
    }

    final discountAmount = _discountAmount(i);
    final paid = i.sellingPrice - discountAmount;
    final k = _customerFactor(i); // paid → customerPays
    final m = _netRevenueFactor(i); // paid → netRevenue
    final customerPays = paid * k;
    final netRevenue = paid * m;
    final vatAmount = customerPays - netRevenue;

    final gatewayFee =
        customerPays * i.paymentGatewayPercent + i.paymentGatewayFixed;
    final platformFee = customerPays * i.platformCommissionPercent;
    final returnsCost = i.returnRate * i.costPerReturn;

    final costs = CostBreakdown(
      productCost: i.productCost,
      shipping: i.shippingCost,
      packaging: i.packagingCost,
      paymentGateway: gatewayFee,
      platformCommission: platformFee,
      ads: i.adCostPerOrder,
      returns: returnsCost,
    );

    final netProfit = netRevenue - costs.total;
    final margin = netRevenue > 0 ? netProfit / netRevenue : null;
    final roc = costs.total > 0 ? netProfit / costs.total : null;

    final minPrice = priceForMargin(i, 0);
    final suggested = priceForMargin(i, i.targetMargin);

    int? breakEvenUnits;
    if (i.monthlyFixedCosts <= 0) {
      breakEvenUnits = 0;
    } else if (netProfit > epsilon) {
      breakEvenUnits = (i.monthlyFixedCosts / netProfit - 1e-9).ceil();
    } else {
      breakEvenUnits = null;
    }

    return ProfitResult(
      input: i,
      discountAmount: discountAmount,
      priceAfterDiscount: paid,
      customerPays: customerPays,
      vatAmount: vatAmount,
      netRevenue: netRevenue,
      costs: costs,
      netProfit: netProfit,
      profitMargin: margin,
      returnOnCost: roc,
      minimumSellingPrice: minPrice,
      suggestedPrice: suggested,
      breakEvenUnits: breakEvenUnits,
      maxAdCostPerOrder: math.max(0, netProfit + i.adCostPerOrder),
      verdict: verdictFor(netProfit, margin),
    );
  }

  static ProfitVerdict verdictFor(double netProfit, double? margin) {
    if (netProfit < -epsilon) return ProfitVerdict.loss;
    if (netProfit.abs() <= epsilon) return ProfitVerdict.breakEven;
    final mg = margin ?? 0;
    if (mg >= excellentMargin) return ProfitVerdict.excellent;
    if (mg >= goodMargin) return ProfitVerdict.good;
    return ProfitVerdict.weak;
  }

  /// يحسب سعر البيع (قبل الخصم وبنفس أساس الضريبة المُدخل) اللازم
  /// لتحقيق هامش ربح [margin] من صافي الإيراد، مع إبقاء بقية المدخلات ثابتة.
  ///
  /// الاشتقاق: الربح = paid·m − paid·k·f − gf − F = margin · paid·m
  ///   ⇒ paid = (gf + F) / (m(1 − margin) − k·f)
  ///   ثم: السعر = paid + خصم ثابت، أو paid / (1 − نسبة الخصم).
  static double? priceForMargin(ProfitInput i, double margin) {
    final k = _customerFactor(i);
    final m = _netRevenueFactor(i);
    final f = i.paymentGatewayPercent + i.platformCommissionPercent;
    final fixed = i.productCost +
        i.shippingCost +
        i.packagingCost +
        i.adCostPerOrder +
        i.returnRate * i.costPerReturn +
        i.paymentGatewayFixed;
    final denom = m * (1 - margin) - k * f;
    if (denom <= 1e-12) return null;
    final paid = fixed / denom;
    switch (i.discountType) {
      case DiscountType.none:
        return paid;
      case DiscountType.fixed:
        return paid + i.discountValue;
      case DiscountType.percent:
        if (i.discountValue >= 1) return null;
        return paid / (1 - i.discountValue);
    }
  }

  static double _discountAmount(ProfitInput i) {
    switch (i.discountType) {
      case DiscountType.none:
        return 0;
      case DiscountType.percent:
        return i.sellingPrice * i.discountValue;
      case DiscountType.fixed:
        return math.min(i.discountValue, i.sellingPrice);
    }
  }

  static double _customerFactor(ProfitInput i) =>
      i.priceIncludesVat ? 1 : 1 + i.vatRate;

  static double _netRevenueFactor(ProfitInput i) =>
      i.priceIncludesVat ? 1 / (1 + i.vatRate) : 1;

  /// يحاكي أثر تغيير تكلفة الشحن على الربح (تستخدمه شاشة المساعد).
  static ProfitResult withShippingChange(ProfitInput i, double deltaPercent) {
    return calculate(
      i.copyWith(shippingCost: i.shippingCost * (1 + deltaPercent)),
    );
  }
}

/// تقريب مالي إلى هللتين بطريقة "نصف للأعلى" بعيداً عن الصفر.
double roundMoney(double v) {
  if (v.isNaN || v.isInfinite) return v;
  final scaled = (v.abs() * 100 + 1e-9).round() / 100;
  return v < 0 ? -scaled : scaled;
}
