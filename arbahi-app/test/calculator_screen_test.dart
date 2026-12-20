import 'package:arbahi/core/models.dart';
import 'package:arbahi/data/repository.dart';
import 'package:arbahi/state/app_state.dart';
import 'package:arbahi/ui/screens/calculator_screen.dart';
import 'package:arbahi/ui/format.dart';
import 'package:arbahi/ui/screens/products_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class MemRepo implements ArbahiRepository {
  final products = <Product>[];
  final sales = <SaleEntry>[];
  StoreProfile? profile;
  @override
  Future<void> addSale(SaleEntry s) async => sales.add(s);
  @override
  Future<void> deleteProduct(String id) async =>
      products.removeWhere((p) => p.id == id);
  @override
  Future<void> deleteSale(String id) async =>
      sales.removeWhere((s) => s.id == id);
  @override
  Future<List<Product>> loadProducts() async => products;
  @override
  Future<StoreProfile?> loadProfile() async => profile;
  @override
  Future<List<SaleEntry>> loadSales() async => sales;
  @override
  Future<void> saveProduct(Product p) async {
    products.removeWhere((x) => x.id == p.id);
    products.add(p);
  }
  @override
  Future<void> saveProfile(StoreProfile p) async => profile = p;
}

Widget wrap(AppState s, Widget child) => ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

void main() {
  testWidgets('الحاسبة تعرض 55 ريال و36.7% لمثال المواصفات ثم تحفظ المنتج',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final repo = MemRepo();
    final s = AppState(repo, demoMode: true);
    await tester.pumpWidget(wrap(s, const CalculatorScreen(asTab: true)));

    Future<void> type(String label, String v) async {
      await tester.enterText(find.widgetWithText(TextField, label), v);
    }

    await type('اسم المنتج', 'عطر');
    await type('سعر البيع', '150');
    await type('تكلفة شراء المنتج', '50');
    await type('تكلفة الشحن', '20');
    await type('تكلفة الإعلان لكل طلب', '15');
    await tester.tap(find.textContaining('تكاليف إضافية'));
    await tester.pump();
    await type('تكلفة التغليف', '10');
    await tester.pump();

    expect(find.text(sar(55)), findsWidgets);
    expect(find.text(pct(36.67)), findsOneWidget);
    expect(find.text('ممتاز'), findsOneWidget);

    await tester.tap(find.text('حفظ كمنتج'));
    await tester.pumpAndSettle();
    expect(repo.products.single.name, 'عطر');
    expect(repo.products.single.result.netProfit, 55);
  });

  testWidgets('الأرقام العربية الهندية مقبولة', (tester) async {
    final s = AppState(MemRepo(), demoMode: true);
    await tester.pumpWidget(wrap(s, const CalculatorScreen(asTab: true)));
    await tester.enterText(find.widgetWithText(TextField, 'سعر البيع'), '١٠٠');
    await tester.enterText(
        find.widgetWithText(TextField, 'تكلفة شراء المنتج'), '٤٠');
    await tester.pump();
    expect(find.text(sar(60)), findsWidgets);
  });

  testWidgets('قائمة المنتجات: تصفية الخاسرة', (tester) async {
    final s = AppState(MemRepo(), demoMode: true);
    await s.seedDemo();
    await tester.pumpWidget(wrap(s, const ProductsScreen()));
    expect(find.text('ساعة ذكية'), findsOneWidget);
    expect(find.text('عطر عود فاخر'), findsOneWidget);
    await tester.tap(find.textContaining('الخاسرة'));
    await tester.pump();
    expect(find.text('ساعة ذكية'), findsOneWidget);
    expect(find.text('عطر عود فاخر'), findsNothing);
  });
}
