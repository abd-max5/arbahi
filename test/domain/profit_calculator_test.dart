import 'package:arbahi/domain/calculator/profit_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

const _c = 0.0001;

void main() {
  group('مثال أ: سعر شامل الضريبة 15% (الحالة الشائعة في السعودية)', () {
    // سعر 115 شامل → صافي 100 + ضريبة 15
    const input = ProfitInput(
      sellingPrice: 115,
      productCost: 40,
      shippingCost: 20,
      packagingCost: 3,
      paymentGatewayPercent: 0.0275,
      paymentGatewayFixed: 1,
      adCostPerOrder: 10,
      vatRate: 0.15,
      priceIncludesVat: true,
      monthlyFixedCosts: 1000,
    );
    final r = ProfitCalculator.calculate(input);

    test('الإيراد والضريبة', () {
      expect(r.customerPays, closeTo(115, _c));
      expect(r.netRevenue, closeTo(100, _c));
      expect(r.vatAmount, closeTo(15, _c));
    });

    test('رسوم البوابة تُحسب على المبلغ المدفوع شامل الضريبة', () {
      expect(r.costs.paymentGateway, closeTo(115 * 0.0275 + 1, _c));
      expect(r.costs.paymentGateway, closeTo(4.1625, _c));
    });

    test('إجمالي التكلفة وصافي الربح والهامش', () {
      expect(r.totalCost, closeTo(77.1625, _c));
      expect(r.netProfit, closeTo(22.8375, _c));
      expect(r.profitMargin, closeTo(0.228375, _c));
      expect(r.returnOnCost, closeTo(22.8375 / 77.1625, _c));
      expect(r.verdict, ProfitVerdict.good);
      expect(r.isProfitable, isTrue);
    });

    test('الحد الأدنى لسعر البيع = 74 / (1/1.15 − 0.0275)', () {
      expect(r.minimumSellingPrice, closeTo(87.8794, 0.001));
      final atMin = ProfitCalculator.calculate(
        input.copyWith(sellingPrice: r.minimumSellingPrice),
      );
      expect(atMin.netProfit, closeTo(0, _c));
      expect(atMin.verdict, ProfitVerdict.breakEven);
    });

    test('السعر المقترح يحقق الهامش المستهدف 20% بالضبط', () {
      final atTarget = ProfitCalculator.calculate(
        input.copyWith(sellingPrice: r.suggestedPrice),
      );
      expect(atTarget.profitMargin, closeTo(0.20, _c));
    });

    test('نقطة التعادل: ⌈1000 / 22.8375⌉ = 44 وحدة', () {
      expect(r.breakEvenUnits, 44);
    });

    test('أقصى تكلفة إعلان لكل طلب = الربح + الإعلان الحالي', () {
      expect(r.maxAdCostPerOrder, closeTo(32.8375, _c));
      final atMaxAd = ProfitCalculator.calculate(
        input.copyWith(adCostPerOrder: r.maxAdCostPerOrder),
      );
      expect(atMaxAd.netProfit, closeTo(0, _c));
    });
  });

  group('مثال ب: سعر غير شامل الضريبة + خصم نسبة + منصة + مرتجعات', () {
    const input = ProfitInput(
      sellingPrice: 200,
      productCost: 70,
      shippingCost: 25,
      packagingCost: 5,
      paymentGatewayPercent: 0.025,
      platformCommissionPercent: 0.05,
      adCostPerOrder: 15,
      vatRate: 0.15,
      priceIncludesVat: false,
      discountType: DiscountType.percent,
      discountValue: 0.10,
      returnRate: 0.10,
      costPerReturn: 30,
    );
    final r = ProfitCalculator.calculate(input);

    test('الخصم والضريبة', () {
      expect(r.discountAmount, closeTo(20, _c));
      expect(r.priceAfterDiscount, closeTo(180, _c));
      expect(r.customerPays, closeTo(207, _c));
      expect(r.netRevenue, closeTo(180, _c));
      expect(r.vatAmount, closeTo(27, _c));
    });

    test('تفصيل التكاليف', () {
      expect(r.costs.paymentGateway, closeTo(5.175, _c));
      expect(r.costs.platformCommission, closeTo(10.35, _c));
      expect(r.costs.returns, closeTo(3, _c));
      expect(r.totalCost, closeTo(133.525, _c));
    });

    test('الربح والتصنيف', () {
      expect(r.netProfit, closeTo(46.475, _c));
      expect(r.profitMargin, closeTo(46.475 / 180, _c));
      expect(r.verdict, ProfitVerdict.excellent);
    });

    test('الحد الأدنى للسعر يأخذ الخصم بالحسبان', () {
      final atMin = ProfitCalculator.calculate(
        input.copyWith(sellingPrice: r.minimumSellingPrice),
      );
      expect(atMin.netProfit, closeTo(0, _c));
    });

    test('لا تكاليف ثابتة → نقطة التعادل صفر', () {
      expect(r.breakEvenUnits, 0);
    });
  });

  group('منتج خاسر', () {
    const input = ProfitInput(
      sellingPrice: 50,
      productCost: 35,
      shippingCost: 18,
      vatRate: 0.15,
      monthlyFixedCosts: 500,
    );
    final r = ProfitCalculator.calculate(input);

    test('يُصنف خاسراً مع قيمة الخسارة', () {
      expect(r.netRevenue, closeTo(50 / 1.15, _c));
      expect(r.netProfit, closeTo(50 / 1.15 - 53, _c));
      expect(r.verdict, ProfitVerdict.loss);
      expect(r.isProfitable, isFalse);
      expect(r.profitMargin! < 0, isTrue);
    });

    test('الحد الأدنى للسعر = 53 × 1.15', () {
      expect(r.minimumSellingPrice, closeTo(60.95, _c));
    });

    test('لا نقطة تعادل لمنتج خاسر', () {
      expect(r.breakEvenUnits, isNull);
    });

    test('أقصى إعلان لا يكون سالباً', () {
      expect(r.maxAdCostPerOrder, 0);
    });
  });

  group('حالات خاصة', () {
    test('خصم ثابت بدون ضريبة', () {
      final r = ProfitCalculator.calculate(
        const ProfitInput(
          sellingPrice: 100,
          productCost: 50,
          discountType: DiscountType.fixed,
          discountValue: 10,
        ),
      );
      expect(r.priceAfterDiscount, 90);
      expect(r.netProfit, closeTo(40, _c));
      expect(r.minimumSellingPrice, closeTo(60, _c));
      expect(r.verdict, ProfitVerdict.excellent);
    });

    test('العمولات تستهلك كامل الإيراد → لا يوجد سعر تعادل', () {
      final r = ProfitCalculator.calculate(
        const ProfitInput(
          sellingPrice: 100,
          productCost: 10,
          paymentGatewayPercent: 0.5,
          platformCommissionPercent: 0.5,
        ),
      );
      expect(r.minimumSellingPrice, isNull);
      expect(r.suggestedPrice, isNull);
      expect(r.verdict, ProfitVerdict.loss);
    });

    test('نقطة التعادل عند القسمة التامة لا تُقرّب للأعلى', () {
      final r = ProfitCalculator.calculate(
        const ProfitInput(
          sellingPrice: 100,
          productCost: 60,
          monthlyFixedCosts: 400,
        ),
      );
      expect(r.netProfit, closeTo(40, _c));
      expect(r.breakEvenUnits, 10);
    });

    test('منتج بدون تكاليف: الهامش 100% والعائد على التكلفة غير معرّف', () {
      final r = ProfitCalculator.calculate(
        const ProfitInput(sellingPrice: 10),
      );
      expect(r.profitMargin, closeTo(1, _c));
      expect(r.returnOnCost, isNull);
      expect(r.minimumSellingPrice, closeTo(0, _c));
    });

    test('حدود التصنيف', () {
      expect(ProfitCalculator.verdictFor(0.001, 0.0), ProfitVerdict.breakEven);
      expect(ProfitCalculator.verdictFor(-0.01, -0.1), ProfitVerdict.loss);
      expect(ProfitCalculator.verdictFor(5, 0.0999), ProfitVerdict.weak);
      expect(ProfitCalculator.verdictFor(5, 0.10), ProfitVerdict.good);
      expect(ProfitCalculator.verdictFor(5, 0.25), ProfitVerdict.excellent);
    });

    test('محاكاة ارتفاع الشحن 20%', () {
      const input = ProfitInput(
        sellingPrice: 100,
        productCost: 50,
        shippingCost: 20,
      );
      final after = ProfitCalculator.withShippingChange(input, 0.20);
      expect(after.costs.shipping, closeTo(24, _c));
      expect(after.netProfit, closeTo(26, _c));
    });
  });

  group('التحقق من المدخلات', () {
    test('سعر صفر أو سالب مرفوض', () {
      expect(
        const ProfitInput(sellingPrice: 0).validate().map((e) => e.field),
        contains(InputField.sellingPrice),
      );
      expect(
        () => ProfitCalculator.calculate(const ProfitInput(sellingPrice: -5)),
        throwsArgumentError,
      );
    });

    test('تكاليف سالبة مرفوضة', () {
      final errs = const ProfitInput(
        sellingPrice: 10,
        productCost: -1,
        shippingCost: -1,
      ).validate().map((e) => e.field);
      expect(errs, containsAll([InputField.productCost, InputField.shippingCost]));
    });

    test('النسب يجب أن تكون بين 0 و 1', () {
      final errs = const ProfitInput(
        sellingPrice: 10,
        vatRate: 1.5,
        returnRate: 1,
        paymentGatewayPercent: -0.1,
      ).validate().map((e) => e.field);
      expect(
        errs,
        containsAll([
          InputField.vatRate,
          InputField.returnRate,
          InputField.paymentGatewayPercent,
        ]),
      );
    });

    test('خصم ثابت أكبر من أو يساوي السعر مرفوض', () {
      expect(
        const ProfitInput(
          sellingPrice: 10,
          discountType: DiscountType.fixed,
          discountValue: 10,
        ).validate(),
        isNotEmpty,
      );
    });

    test('مدخلات صالحة لا تُرجع أخطاء', () {
      expect(
        const ProfitInput(sellingPrice: 10, productCost: 5).validate(),
        isEmpty,
      );
    });
  });

  group('التقريب المالي', () {
    test('نصف للأعلى وإلى هللتين', () {
      expect(roundMoney(1.005), 1.01);
      expect(roundMoney(2.675), 2.68);
      expect(roundMoney(-1.005), -1.01);
      expect(roundMoney(22.8375), 22.84);
      expect(roundMoney(0), 0);
    });
  });

  group('خاصية: الربح عند الحد الأدنى للسعر = صفر لمجموعة عشوائية', () {
    test('200 حالة', () {
      var seed = 42;
      double rnd() {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        return seed / 0x7fffffff;
      }

      for (var n = 0; n < 200; n++) {
        final input = ProfitInput(
          sellingPrice: 10 + rnd() * 990,
          productCost: rnd() * 300,
          shippingCost: rnd() * 50,
          packagingCost: rnd() * 10,
          paymentGatewayPercent: rnd() * 0.05,
          paymentGatewayFixed: rnd() * 2,
          platformCommissionPercent: rnd() * 0.2,
          adCostPerOrder: rnd() * 40,
          vatRate: rnd() > 0.5 ? 0.15 : 0,
          priceIncludesVat: rnd() > 0.5,
          discountType: DiscountType.values[(rnd() * 3).floor() % 3],
          discountValue: rnd() * 0.3,
          returnRate: rnd() * 0.2,
          costPerReturn: rnd() * 40,
        );
        // الخصم الثابت يجب أن يبقى أقل من السعر
        final safe = input.discountType == DiscountType.fixed
            ? input.copyWith(discountValue: input.sellingPrice * 0.2)
            : input;
        final r = ProfitCalculator.calculate(safe);
        // صافي الربح = الإيراد − مجموع التفصيل
        expect(r.netProfit, closeTo(r.netRevenue - r.costs.total, 1e-9));
        final min = r.minimumSellingPrice;
        expect(min, isNotNull);
        final atMin = ProfitCalculator.calculate(
          safe.discountType == DiscountType.fixed
              ? safe.copyWith(sellingPrice: min)
              : safe.copyWith(sellingPrice: min),
        );
        expect(atMin.netProfit, closeTo(0, 1e-6), reason: 'case $n');
      }
    });
  });
}
