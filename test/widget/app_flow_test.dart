import 'package:arbahi/core/utils/format.dart';
import 'package:arbahi/data/auth_service.dart';
import 'package:arbahi/data/local_repository.dart';
import 'package:arbahi/domain/calculator/profit_calculator.dart';
import 'package:arbahi/domain/models/product.dart';
import 'package:arbahi/domain/models/store_profile.dart';
import 'package:arbahi/features/products/products_screens.dart';
import 'package:arbahi/main.dart';
import 'package:arbahi/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// يشغّل التطبيق كاملاً في الوضع التجريبي مع مستخدم مسجل ومتجر مُعد.
Future<SharedPreferences> _pumpApp(WidgetTester tester, {bool onboarded = true}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final auth = DemoAuthService(prefs);
  await auth.signInWithEmail('owner@store.sa', 'secret123');
  final uid = auth.currentUser!.id;
  await LocalRepository(prefs, uid).saveProfile(
    StoreProfile(
      userId: uid,
      fullName: 'سارة',
      storeName: 'متجر الورد',
      onboarded: onboarded,
      defaultGatewayPercent: 0.0275,
      defaultGatewayFixed: 1,
    ),
  );
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
      child: const ArbahiApp(),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  testWidgets('غير المسجل يرى شاشة الترحيب بالعربية RTL', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
        child: const ArbahiApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('أرباحي'), findsOneWidget);
    expect(find.text('اعرف ربحك الحقيقي'), findsOneWidget);
    expect(find.text('إنشاء حساب'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('أرباحي')));
    expect(dir, TextDirection.rtl);
  });

  testWidgets('مستخدم لم يُكمل الإعداد يُوجَّه لشاشة إعداد المتجر', (tester) async {
    await _pumpApp(tester, onboarded: false);
    expect(find.text('إعداد المتجر'), findsOneWidget);
  });

  testWidgets('لوحة التحكم تظهر للمستخدم المُعد', (tester) async {
    await _pumpApp(tester);
    expect(find.textContaining('سارة'), findsOneWidget);
    expect(find.text('صافي الربح هذا الشهر'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('لا توجد منتجات بعد'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('لا توجد منتجات بعد'), findsOneWidget);
  });

  testWidgets('إضافة منتج من الحاسبة: النتيجة الحية تطابق المحرك ويُحفظ المنتج', (tester) async {
    final prefs = await _pumpApp(tester);
    await tester.tap(find.text('الحاسبة'));
    await tester.pumpAndSettle();

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('اسم المنتج'), 'عطر عود');
    await tester.enterText(field('سعر البيع'), '١١٥'); // أرقام عربية
    await tester.enterText(field('تكلفة الشراء'), '40');
    await tester.enterText(field('تكلفة الشحن'), '20');
    await tester.enterText(field('تكلفة التغليف'), '3');
    await tester.pumpAndSettle();

    // 115 شامل الضريبة → صافي 100؛ بوابة 2.75%+1 = 4.1625؛ التكلفة 67.1625؛ الربح 32.8375
    final expected = ProfitCalculator.calculate(
      const ProfitInput(
        sellingPrice: 115,
        productCost: 40,
        shippingCost: 20,
        packagingCost: 3,
        paymentGatewayPercent: 0.0275,
        paymentGatewayFixed: 1,
        vatRate: 0.15,
      ),
    );
    expect(expected.netProfit, closeTo(32.8375, 1e-9));
    expect(find.text(Fmt.money(expected.netProfit)), findsWidgets);

    await tester.tap(find.text('حفظ كمنتج'));
    await tester.pumpAndSettle();

    final uid = DemoAuthService(prefs).currentUser!.id;
    final data = await LocalRepository(prefs, uid).load();
    expect(data.products.single.name, 'عطر عود');
    expect(data.products.single.result.netProfit, closeTo(32.8375, 1e-9));
    // انتقل لصفحة تفاصيل المنتج
    expect(find.text('تسجيل بيع'), findsWidgets);
  });

  testWidgets('الباقة المجانية تمنع المنتج الرابع وتعرض الترقية', (tester) async {
    final prefs = await _pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(ArbahiApp)));
    final ctrl = container.read(storeProvider.notifier);
    for (var i = 0; i < 3; i++) {
      await ctrl.saveProduct(name: 'p$i', input: ProfitInput(sellingPrice: 10.0 + i));
    }
    await tester.pumpAndSettle();
    expect(prefs.getKeys().any((k) => k.endsWith('.products')), isTrue);

    await tester.tap(find.text('المنتجات'));
    await tester.pumpAndSettle();
    expect(find.text('3 من 3'), findsOneWidget);

    await tester.tap(find.text('إضافة منتج').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'اسم المنتج'), 'رابع');
    await tester.enterText(find.widgetWithText(TextFormField, 'سعر البيع'), '50');
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ كمنتج'));
    await tester.pumpAndSettle();
    expect(find.text('وصلت لحد الباقة المجانية'), findsOneWidget);
  });

  testWidgets('تبديل اللغة إلى الإنجليزية يغير الاتجاه LTR', (tester) async {
    await _pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(ArbahiApp)));
    await container.read(settingsProvider.notifier).setLanguage('en');
    await tester.pumpAndSettle();
    expect(find.text('Net profit this month'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('Net profit this month'))), TextDirection.ltr);
  });

  test('تصفية وترتيب المنتجات', () {
    Product p(String name, double price, double cost) => Product(
          id: name,
          name: name,
          input: ProfitInput(sellingPrice: price, productCost: cost),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );
    final list = [p('A', 100, 90), p('B', 50, 70), p('C', 100, 20)];
    expect(filterProducts(list).map((e) => e.name), ['C', 'A', 'B']);
    expect(filterProducts(list, filter: ProductFilter.losing).map((e) => e.name), ['B']);
    expect(filterProducts(list, query: 'c').map((e) => e.name), ['C']);
    expect(filterProducts(list, sort: ProductSort.name).map((e) => e.name), ['A', 'B', 'C']);
  });

  test('تحليل الأرقام العربية', () {
    expect(parseLocalizedNumber('١٢٫٥'), 12.5);
    expect(parseLocalizedNumber('1,234.5'), 1234.5);
    expect(parseLocalizedNumber('12,5'), 12.5);
    expect(parseLocalizedNumber('۲۰'), 20);
    expect(parseLocalizedNumber(''), isNull);
    expect(parseLocalizedNumber('abc'), isNull);
  });
}
