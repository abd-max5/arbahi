# أرباحي – Arbahi

**اعرف ربحك الحقيقي** — تطبيق Flutter (Android / iOS) لأصحاب المتاجر الإلكترونية في السعودية لحساب صافي الربح الحقيقي لكل منتج بعد الشحن والتغليف وبوابة الدفع وعمولة المنصة والإعلانات والضريبة والخصومات والمرتجعات.

## التشغيل السريع (الوضع التجريبي)

```bash
flutter pub get
flutter run            # بدون أي مفاتيح: يعمل في الوضع التجريبي محلياً
```

بدون `SUPABASE_URL` يعمل التطبيق بالكامل محلياً: حساب تجريبي، تخزين على الجهاز، ومشتريات تجريبية. مناسب للتطوير والعرض.

## التشغيل مع الخادم (الإنتاج)

```bash
cp env/example.json env/prod.json   # عبّئ القيم (الملف مستثنى من git)
flutter run --dart-define-from-file=env/prod.json
flutter build appbundle --release --dart-define-from-file=env/prod.json
flutter build ipa       --release --dart-define-from-file=env/prod.json
```

خطوات النشر الكاملة (Supabase، تسجيل Google/Apple، الاشتراكات، التوقيع، المتاجر) في [docs/RELEASE.md](docs/RELEASE.md).

## البنية

```
lib/
  core/        الثيم، الترجمة (ar/en)، التنسيق والأرقام العربية، الإعدادات
  domain/      منطق نقي قابل للاختبار
    calculator/  محرك الربح (ProfitCalculator)
    analytics/   ملخصات الفترات والمقارنات
    assistant/   محرك التوصيات المحلي + سياق الذكاء الاصطناعي (بدون بيانات شخصية)
    models/      المنتج، البيع، المصروف، ملف المتجر، الباقات
  data/        المستودعات (محلي / Supabase)، المصادقة، المشتريات، المساعد
  state/       مزودات Riverpod
  features/    الشاشات
  app/         التوجيه (go_router)
supabase/
  migrations/  الجداول + RLS + حد الباقة المجانية + حماية عمود الباقة
  functions/   arbahi-assistant (Claude) و verify-purchase (Apple/Google)
  tests/       اختبارات أمان RLS على Postgres
test/          اختبارات الحسابات والتحليلات والترجمة والواجهة والتصدير
```

### نموذج الحساب (مختصر)

- السعر يُدخل شاملاً الضريبة (افتراضياً) أو غير شامل؛ الضريبة 15% لا تُحتسب ربحاً.
- رسوم البوابة والعمولة تُحسب على المبلغ الذي يدفعه العميل بعد الخصم.
- المرتجعات: نسبة × (تكلفة المرتجع + خسارة الإيراد).
- الحد الأدنى للسعر وسعر الهامش المستهدف يُحلّان جبرياً، ونقطة التعادل = التكاليف الثابتة الشهرية ÷ ربح الوحدة.

## الاختبار

```bash
flutter analyze
flutter test                       # 69 اختباراً
# اختبارات RLS (تحتاج Postgres محلي):
psql -f supabase/tests/supabase_stub.sql -f supabase/migrations/20261203000000_init.sql -f supabase/tests/rls_test.sql
```

## الأيقونات

`python3 tool/make_icons.py` يولّد أيقونات Android وiOS والويب من تصميم واحد.

## الخط

IBM Plex Sans Arabic — رخصة SIL Open Font License (`assets/fonts/OFL.txt`).
