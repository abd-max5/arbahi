import 'package:arbahi/core/profit_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // مثال المواصفات: سعر 150، تكلفة 50، شحن 20، إعلان 15، رسوم وتغليف 10.
  const specExample = ProfitInput(
    sellingPrice: 150,
    productCost: 50,
    shippingCost: 20,
    adCostPerOrder: 15,
    packagingCost: 10,
  );

  group('مثال المواصفات', () {
    final r = ProfitCalculator.calculate(specExample);
    test('صافي الربح 55 ريال', () => expect(r.netProfit, 55));
    test('إجمالي التكلفة 95 ريال', () => expect(r.totalCost, 95));
    test('هامش الربح 36.7%', () {
      expect(r.marginPercent, 36.67);
      expect(r.marginPercent.toStringAsFixed(1), '36.7');
    });
    test('العائد على التكلفة 57.89%', () => expect(r.roiPercent, 57.89));
    test('أقل سعر بيع = 95', () => expect(r.minimumSellingPrice, 95));
    test('سعر هامش 30% = 135.71', () => expect(r.suggestedPrice, 135.71));
    test('أقصى إعلان لكل طلب = 70', () => expect(r.maxAdCostPerOrder, 70));
    test('الحكم: ممتاز', () => expect(r.verdict, ProfitVerdict.excellent));
  });

  test('الضريبة 15% شاملة في السعر 115 تُخصم من الإيراد', () {
    final r = ProfitCalculator.calculate(const ProfitInput(
        sellingPrice: 115, productCost: 50, taxPercent: 15, priceIncludesTax: true));
    expect(r.taxAmount, 15);
    expect(r.netRevenue, 100);
    expect(r.netProfit, 50);
    expect(r.marginPercent, 50);
    // أقل سعر شامل الضريبة = 50 × 1.15
    expect(r.minimumSellingPrice, 57.5);
  });

  test('السعر غير شامل الضريبة لا يُخصم منه شيء', () {
    final r = ProfitCalculator.calculate(const ProfitInput(
        sellingPrice: 100, productCost: 40, taxPercent: 15));
    expect(r.taxAmount, 0);
    expect(r.netProfit, 60);
  });

  test('عمولة البوابة 2.5% + 1 ريال وعمولة المنصة 5% والخصم', () {
    final r = ProfitCalculator.calculate(const ProfitInput(
      sellingPrice: 220,
      discount: 20,
      productCost: 80,
      paymentGatewayPercent: 2.5,
      paymentGatewayFixed: 1,
      platformPercent: 5,
    ));
    expect(r.effectivePrice, 200);
    expect(r.paymentGatewayFee, 6); // 200×2.5% + 1
    expect(r.platformFee, 10);
    expect(r.totalCost, 96);
    expect(r.netProfit, 104);
    expect(r.marginPercent, 52);
    // P = 20 + 81 / (1 − 0.075) = 107.57
    expect(r.minimumSellingPrice, 107.57);
    final check = ProfitCalculator.calculate(const ProfitInput(
      sellingPrice: 107.57,
      discount: 20,
      productCost: 80,
      paymentGatewayPercent: 2.5,
      paymentGatewayFixed: 1,
      platformPercent: 5,
    ));
    expect(check.netProfit.abs(), lessThanOrEqualTo(0.01));
  });

  test('المرتجعات: 10% × 30 ريال = 3 ريال لكل طلب', () {
    final r = ProfitCalculator.calculate(specExample.copyWith(
        returnRatePercent: 10, costPerReturn: 30));
    expect(r.returnsCost, 3);
    expect(r.netProfit, 52);
  });

  test('السعر المقترح يحقق هامش 30% فعلاً (مع ضريبة وعمولات)', () {
    final base = const ProfitInput(
      sellingPrice: 99,
      productCost: 45,
      shippingCost: 18,
      packagingCost: 3,
      adCostPerOrder: 12,
      paymentGatewayPercent: 2.75,
      paymentGatewayFixed: 1,
      platformPercent: 3,
      taxPercent: 15,
      priceIncludesTax: true,
      discount: 5,
    );
    final r = ProfitCalculator.calculate(base);
    final atSuggested =
        ProfitCalculator.calculate(base.copyWith(sellingPrice: r.suggestedPrice));
    expect(atSuggested.marginPercent, closeTo(30, 0.02));
    final atMin =
        ProfitCalculator.calculate(base.copyWith(sellingPrice: r.minimumSellingPrice));
    expect(atMin.netProfit.abs(), lessThanOrEqualTo(0.01));
  });

  test('منتج خاسر: حكم وتوصية برفع السعر', () {
    final r = ProfitCalculator.calculate(const ProfitInput(
        sellingPrice: 60, productCost: 40, shippingCost: 25, adCostPerOrder: 10));
    expect(r.netProfit, -15);
    expect(r.verdict, ProfitVerdict.loss);
    expect(r.isProfitable, isFalse);
    expect(r.minimumSellingPrice, 75);
    expect(r.recommendation, contains('75.00'));
    expect(r.marginPercent, -25);
  });

  test('هامش ضعيف وتعادل', () {
    expect(
        ProfitCalculator.calculate(const ProfitInput(sellingPrice: 100, productCost: 95))
            .verdict,
        ProfitVerdict.weak);
    expect(
        ProfitCalculator.calculate(const ProfitInput(sellingPrice: 100, productCost: 100))
            .verdict,
        ProfitVerdict.breakEven);
    expect(
        ProfitCalculator.calculate(const ProfitInput(sellingPrice: 100, productCost: 80))
            .verdict,
        ProfitVerdict.good);
  });

  test('نقطة التعادل: 1000 ريال شهرياً ÷ 55 = 19 طلب', () {
    final r = ProfitCalculator.calculate(
        specExample.copyWith(monthlyFixedCosts: 1000));
    expect(r.breakEvenOrders, 19);
    final exact = ProfitCalculator.calculate(
        specExample.copyWith(monthlyFixedCosts: 1100));
    expect(exact.breakEvenOrders, 20);
  });

  test('العمولات 100% لا تعطي سعراً أدنى', () {
    final r = ProfitCalculator.calculate(const ProfitInput(
        sellingPrice: 100, productCost: 10, platformPercent: 100));
    expect(r.minimumSellingPrice, isNull);
    expect(r.verdict, ProfitVerdict.loss);
  });

  test('التحقق من المدخلات', () {
    expect(const ProfitInput(sellingPrice: 0).validate(), isNotNull);
    expect(const ProfitInput(sellingPrice: 10, productCost: -1).validate(), isNotNull);
    expect(const ProfitInput(sellingPrice: 10, discount: 11).validate(), isNotNull);
    expect(const ProfitInput(sellingPrice: 10, platformPercent: 101).validate(), isNotNull);
    expect(specExample.validate(), isNull);
  });

  test('تقريب الهللات', () {
    expect(ProfitCalculator.round2(1.005), 1.01);
    expect(ProfitCalculator.round2(-1.005), -1.01);
    expect(ProfitCalculator.round2(36.666666), 36.67);
  });

  test('JSON ذهاب وعودة', () {
    final i = specExample.copyWith(taxPercent: 15, priceIncludesTax: true);
    final back = ProfitInput.fromJson(i.toJson());
    expect(ProfitCalculator.calculate(back).netProfit,
        ProfitCalculator.calculate(i).netProfit);
  });
}
