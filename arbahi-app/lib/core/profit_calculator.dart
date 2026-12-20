/// محرك حساب الأرباح في أرباحي.
///
/// كل المعادلات هنا لكل طلب واحد (وحدة واحدة) وبالريال السعودي.
/// النسب المئوية تُدخل كأرقام عادية (15 تعني 15%).
///
/// المعادلات:
///   السعر الفعلي        = سعر البيع − الخصم
///   الضريبة (ضمن السعر) = السعر الفعلي × ض ÷ (1 + ض)     (إذا كان السعر شاملاً الضريبة)
///   صافي الإيراد        = السعر الفعلي − الضريبة
///   عمولة الدفع         = السعر الفعلي × نسبة البوابة + الرسم الثابت للبوابة
///   عمولة المنصة        = السعر الفعلي × نسبة المنصة
///   تكلفة المرتجعات     = نسبة الإرجاع × تكلفة المرتجع الواحد
///   إجمالي التكلفة      = الشراء + الشحن + التغليف + عمولة الدفع + عمولة المنصة
///                          + الإعلان لكل طلب + تكلفة المرتجعات
///   صافي الربح          = صافي الإيراد − إجمالي التكلفة
///   هامش الربح %        = صافي الربح ÷ صافي الإيراد × 100
///   العائد على التكلفة % = صافي الربح ÷ إجمالي التكلفة × 100
///   أقل سعر بيع (ربح صفر):
///       P = الخصم + التكاليف الثابتة ÷ (k − نسب العمولات)   حيث k = 1/(1+ض) أو 1
///   السعر المقترح لهامش m:
///       P = الخصم + التكاليف الثابتة ÷ (k × (1 − m) − نسب العمولات)
///   نقطة التعادل (طلبات) = ⌈المصاريف الشهرية الثابتة ÷ صافي الربح لكل طلب⌉
///   أقصى تكلفة إعلان لكل طلب دون خسارة = صافي الربح + تكلفة الإعلان الحالية
library;

import 'dart:math' as math;

class ProfitInput {
  final double sellingPrice;
  final double productCost;
  final double shippingCost;
  final double packagingCost;

  /// نسبة عمولة بوابة الدفع (مثال: 2.5 تعني 2.5%).
  final double paymentGatewayPercent;

  /// رسم ثابت لكل عملية من بوابة الدفع (ريال).
  final double paymentGatewayFixed;

  /// نسبة عمولة المنصة (سلة، زد، ...).
  final double platformPercent;
  final double adCostPerOrder;

  /// نسبة الضريبة (ضريبة القيمة المضافة في السعودية 15).
  final double taxPercent;

  /// هل سعر البيع شامل الضريبة؟ إذا نعم تُخصم الضريبة من الإيراد.
  final bool priceIncludesTax;

  /// خصم بالريال لكل طلب.
  final double discount;

  /// نسبة الطلبات المرتجعة (مثال: 5 تعني 5%).
  final double returnRatePercent;

  /// التكلفة التي يتحملها المتجر عن كل مرتجع (شحن عكسي، تلف...).
  final double costPerReturn;

  /// مصاريف شهرية ثابتة (اشتراكات، رواتب...) لحساب نقطة التعادل.
  final double monthlyFixedCosts;

  const ProfitInput({
    required this.sellingPrice,
    this.productCost = 0,
    this.shippingCost = 0,
    this.packagingCost = 0,
    this.paymentGatewayPercent = 0,
    this.paymentGatewayFixed = 0,
    this.platformPercent = 0,
    this.adCostPerOrder = 0,
    this.taxPercent = 0,
    this.priceIncludesTax = false,
    this.discount = 0,
    this.returnRatePercent = 0,
    this.costPerReturn = 0,
    this.monthlyFixedCosts = 0,
  });

  ProfitInput copyWith({
    double? sellingPrice,
    double? productCost,
    double? shippingCost,
    double? packagingCost,
    double? paymentGatewayPercent,
    double? paymentGatewayFixed,
    double? platformPercent,
    double? adCostPerOrder,
    double? taxPercent,
    bool? priceIncludesTax,
    double? discount,
    double? returnRatePercent,
    double? costPerReturn,
    double? monthlyFixedCosts,
  }) =>
      ProfitInput(
        sellingPrice: sellingPrice ?? this.sellingPrice,
        productCost: productCost ?? this.productCost,
        shippingCost: shippingCost ?? this.shippingCost,
        packagingCost: packagingCost ?? this.packagingCost,
        paymentGatewayPercent:
            paymentGatewayPercent ?? this.paymentGatewayPercent,
        paymentGatewayFixed: paymentGatewayFixed ?? this.paymentGatewayFixed,
        platformPercent: platformPercent ?? this.platformPercent,
        adCostPerOrder: adCostPerOrder ?? this.adCostPerOrder,
        taxPercent: taxPercent ?? this.taxPercent,
        priceIncludesTax: priceIncludesTax ?? this.priceIncludesTax,
        discount: discount ?? this.discount,
        returnRatePercent: returnRatePercent ?? this.returnRatePercent,
        costPerReturn: costPerReturn ?? this.costPerReturn,
        monthlyFixedCosts: monthlyFixedCosts ?? this.monthlyFixedCosts,
      );

  /// يرجع رسالة خطأ بالعربي إذا كانت المدخلات غير منطقية، أو null.
  String? validate() {
    final values = <String, double>{
      'سعر البيع': sellingPrice,
      'تكلفة المنتج': productCost,
      'الشحن': shippingCost,
      'التغليف': packagingCost,
      'عمولة بوابة الدفع': paymentGatewayPercent,
      'الرسم الثابت للبوابة': paymentGatewayFixed,
      'عمولة المنصة': platformPercent,
      'الإعلان': adCostPerOrder,
      'الضريبة': taxPercent,
      'الخصم': discount,
      'نسبة المرتجعات': returnRatePercent,
      'تكلفة المرتجع': costPerReturn,
      'المصاريف الشهرية': monthlyFixedCosts,
    };
    for (final e in values.entries) {
      if (e.value.isNaN || e.value.isInfinite) return '${e.key}: رقم غير صالح';
      if (e.value < 0) return '${e.key} لا يمكن أن يكون سالباً';
    }
    if (sellingPrice <= 0) return 'أدخل سعر بيع أكبر من صفر';
    if (discount > sellingPrice) return 'الخصم أكبر من سعر البيع';
    for (final p in [
      paymentGatewayPercent,
      platformPercent,
      returnRatePercent,
    ]) {
      if (p > 100) return 'النسبة لا يمكن أن تتجاوز 100%';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'selling_price': sellingPrice,
        'product_cost': productCost,
        'shipping_cost': shippingCost,
        'packaging_cost': packagingCost,
        'payment_gateway_percent': paymentGatewayPercent,
        'payment_gateway_fixed': paymentGatewayFixed,
        'platform_percent': platformPercent,
        'ad_cost_per_order': adCostPerOrder,
        'tax_percent': taxPercent,
        'price_includes_tax': priceIncludesTax,
        'discount': discount,
        'return_rate_percent': returnRatePercent,
        'cost_per_return': costPerReturn,
      };

  factory ProfitInput.fromJson(Map<String, dynamic> j) {
    double d(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return ProfitInput(
      sellingPrice: d('selling_price'),
      productCost: d('product_cost'),
      shippingCost: d('shipping_cost'),
      packagingCost: d('packaging_cost'),
      paymentGatewayPercent: d('payment_gateway_percent'),
      paymentGatewayFixed: d('payment_gateway_fixed'),
      platformPercent: d('platform_percent'),
      adCostPerOrder: d('ad_cost_per_order'),
      taxPercent: d('tax_percent'),
      priceIncludesTax: j['price_includes_tax'] == true,
      discount: d('discount'),
      returnRatePercent: d('return_rate_percent'),
      costPerReturn: d('cost_per_return'),
    );
  }
}

enum ProfitVerdict { loss, breakEven, weak, good, excellent }

class ProfitResult {
  final double effectivePrice;
  final double taxAmount;
  final double netRevenue;
  final double paymentGatewayFee;
  final double platformFee;
  final double returnsCost;
  final double totalCost;
  final double netProfit;

  /// هامش الربح كنسبة مئوية من صافي الإيراد.
  final double marginPercent;

  /// العائد على التكلفة كنسبة مئوية.
  final double roiPercent;

  /// أقل سعر بيع لا يحقق خسارة (null إذا كانت العمولات تستهلك كامل السعر).
  final double? minimumSellingPrice;

  /// سعر مقترح لتحقيق هامش 30%.
  final double? suggestedPrice;

  /// عدد الطلبات الشهرية اللازمة لتغطية المصاريف الثابتة
  /// (null إذا لم توجد مصاريف ثابتة أو المنتج خاسر).
  final int? breakEvenOrders;

  /// أقصى تكلفة إعلان لكل طلب قبل أن يصبح المنتج خاسراً.
  final double maxAdCostPerOrder;
  final ProfitVerdict verdict;
  final String recommendation;

  const ProfitResult({
    required this.effectivePrice,
    required this.taxAmount,
    required this.netRevenue,
    required this.paymentGatewayFee,
    required this.platformFee,
    required this.returnsCost,
    required this.totalCost,
    required this.netProfit,
    required this.marginPercent,
    required this.roiPercent,
    required this.minimumSellingPrice,
    required this.suggestedPrice,
    required this.breakEvenOrders,
    required this.maxAdCostPerOrder,
    required this.verdict,
    required this.recommendation,
  });

  bool get isProfitable => netProfit > 0;
}

class ProfitCalculator {
  static const double targetMarginPercent = 30;

  /// تقريب مالي لأقرب هللة (منزلتان عشريتان، تقريب نصف للأعلى).
  static double round2(double v) {
    final r = (v.abs() * 100 + 1e-9).roundToDouble() / 100;
    return v < 0 ? -r : r;
  }

  static ProfitResult calculate(ProfitInput i) {
    final t = i.taxPercent / 100;
    final gw = i.paymentGatewayPercent / 100;
    final pf = i.platformPercent / 100;

    final effectivePrice = i.sellingPrice - i.discount;
    final taxAmount =
        i.priceIncludesTax && t > 0 ? effectivePrice * t / (1 + t) : 0.0;
    final netRevenue = effectivePrice - taxAmount;

    final gatewayFee = effectivePrice * gw + i.paymentGatewayFixed;
    final platformFee = effectivePrice * pf;
    final returnsCost = (i.returnRatePercent / 100) * i.costPerReturn;

    final fixedPerOrder = i.productCost +
        i.shippingCost +
        i.packagingCost +
        i.adCostPerOrder +
        returnsCost +
        i.paymentGatewayFixed;

    final totalCost = fixedPerOrder + effectivePrice * gw + platformFee;
    final netProfit = netRevenue - totalCost;

    final margin = netRevenue > 0 ? netProfit / netRevenue * 100 : 0.0;
    final roi = totalCost > 0 ? netProfit / totalCost * 100 : 0.0;

    final k = i.priceIncludesTax && t > 0 ? 1 / (1 + t) : 1.0;
    final v = gw + pf;
    double? priceFor(double m) {
      final denom = k * (1 - m) - v;
      if (denom <= 0) return null;
      return round2(i.discount + fixedPerOrder / denom);
    }

    final minPrice = priceFor(0);
    final suggested = priceFor(targetMarginPercent / 100);

    int? breakEven;
    if (i.monthlyFixedCosts > 0 && netProfit > 0) {
      breakEven = (i.monthlyFixedCosts / netProfit - 1e-9).ceil();
      breakEven = math.max(breakEven, 1);
    }

    final roundedProfit = round2(netProfit);
    final roundedMargin = round2(margin);
    final verdict = _verdict(roundedProfit, roundedMargin);

    return ProfitResult(
      effectivePrice: round2(effectivePrice),
      taxAmount: round2(taxAmount),
      netRevenue: round2(netRevenue),
      paymentGatewayFee: round2(gatewayFee),
      platformFee: round2(platformFee),
      returnsCost: round2(returnsCost),
      totalCost: round2(totalCost),
      netProfit: roundedProfit,
      marginPercent: roundedMargin,
      roiPercent: round2(roi),
      minimumSellingPrice: minPrice,
      suggestedPrice: suggested,
      breakEvenOrders: breakEven,
      maxAdCostPerOrder: round2(math.max(0, netProfit + i.adCostPerOrder)),
      verdict: verdict,
      recommendation: _recommendation(verdict, i, minPrice, suggested),
    );
  }

  static ProfitVerdict _verdict(double profit, double margin) {
    if (profit < 0) return ProfitVerdict.loss;
    if (profit == 0) return ProfitVerdict.breakEven;
    if (margin < 10) return ProfitVerdict.weak;
    if (margin < 25) return ProfitVerdict.good;
    return ProfitVerdict.excellent;
  }

  static String _fmt(double? v) => v == null ? '-' : v.toStringAsFixed(2);

  static String _recommendation(
    ProfitVerdict v,
    ProfitInput i,
    double? minPrice,
    double? suggested,
  ) {
    switch (v) {
      case ProfitVerdict.loss:
        return minPrice == null
            ? 'المنتج خاسر: العمولات والضريبة تستهلك السعر بالكامل. راجع نسب العمولات.'
            : 'المنتج خاسر. ارفع السعر إلى ${_fmt(minPrice)} ريال على الأقل لتغطية التكاليف، '
                'أو ${_fmt(suggested)} ريال لهامش 30%، أو خفّض الشحن والإعلان.';
      case ProfitVerdict.breakEven:
        return 'المنتج عند نقطة التعادل بلا ربح. السعر المقترح لهامش 30%: ${_fmt(suggested)} ريال.';
      case ProfitVerdict.weak:
        return 'المنتج مربح لكن الهامش ضعيف وأي ارتفاع في الشحن أو الإعلان قد يحوّله لخاسر. '
            'السعر المقترح لهامش 30%: ${_fmt(suggested)} ريال.';
      case ProfitVerdict.good:
        return 'المنتج مربح بهامش جيد. يمكنك تحسينه بتقليل تكلفة الإعلان لكل طلب.';
      case ProfitVerdict.excellent:
        return 'منتج ممتاز بهامش ربح عالٍ. ركّز عليه في الإعلانات.';
    }
  }
}
