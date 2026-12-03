# دليل النشر – أرباحي

قائمة ما يلزم إعداده بحساباتك قبل رفع التطبيق إلى Google Play وApp Store. لا يحتوي المستودع على أي مفاتيح.

## 1) Supabase

1. أنشئ مشروعاً (يفضل منطقة قريبة من السعودية، مثل `eu-central-1` أو `me-*` إن توفرت).
2. طبّق المخطط:
   ```bash
   supabase link --project-ref <ref>
   supabase db push            # يطبّق supabase/migrations/20261203000000_init.sql
   ```
3. **Authentication → URL Configuration**: أضف `sa.arbahi.app://login-callback` إلى Redirect URLs.
4. **Authentication → Providers**:
   - **Email**: فعّل تأكيد البريد، وعرّب قوالب الرسائل (التأكيد، استعادة كلمة المرور).
   - **Google**: أنشئ OAuth Client (Web) في Google Cloud وضع Client ID/Secret.
   - **Apple**: Services ID + Key (Sign in with Apple) من Apple Developer.
5. انشر الدوال والأسرار:
   ```bash
   supabase secrets set ANTHROPIC_API_KEY=... \
     APPLE_ISSUER_ID=... APPLE_KEY_ID=... APPLE_PRIVATE_KEY="$(cat AuthKey_XXXX.p8)" \
     APPLE_BUNDLE_ID=sa.arbahi.app APPLE_ENVIRONMENT=Production \
     GOOGLE_PACKAGE_NAME=sa.arbahi.app GOOGLE_SERVICE_ACCOUNT_JSON="$(cat play-sa.json)"
   supabase functions deploy arbahi-assistant
   supabase functions deploy verify-purchase
   ```
   (`SUPABASE_URL` و`SUPABASE_ANON_KEY` و`SUPABASE_SERVICE_ROLE_KEY` متوفرة تلقائياً داخل الدوال.)
6. ضع رابط المشروع والمفتاح العام في `env/prod.json` (انظر `env/example.json`).

> عمود `plan` في `profiles` لا يكتبه إلا الخادم (service_role)، والباقة المجانية محدودة بـ 3 منتجات على مستوى قاعدة البيانات أيضاً.

## 2) الاشتراكات داخل التطبيق

سياسة Apple وGoogle تُلزم بيع الاشتراكات الرقمية عبر نظامهما (IAP / Play Billing)، لذلك لا تُستخدم بوابات مثل Moyasar داخل التطبيق (يمكن استخدامها لاحقاً لنسخة ويب).

| المعرّف | الباقة | السعر |
|---|---|---|
| `arbahi_pro_monthly` | Pro | 29 ر.س / شهر |
| `arbahi_business_monthly` | Business | 59 ر.س / شهر |

- **App Store Connect**: أنشئ مجموعة اشتراك واحدة تضم المنتجين (Business أعلى مستوى)، وأنشئ مفتاح **In-App Purchase** API (لـ APPLE_KEY_ID/ISSUER/PRIVATE_KEY). يُنصح بإعداد App Store Server Notifications لاحقاً.
- **Play Console**: أنشئ الاشتراكين مع Base plan شهري، واربط حساب خدمة من Google Cloud بصلاحية *View financial data / Manage orders* (لـ GOOGLE_SERVICE_ACCOUNT_JSON).
- أكمل اتفاقيات الدفع والضرائب والحساب البنكي في المتجرين.

## 3) iOS (يحتاج Mac + Xcode)

1. `open ios/Runner.xcworkspace` → Signing & Capabilities: اختر الفريق، Bundle ID `sa.arbahi.app`.
2. أضف القدرات: **Sign in with Apple** و**In-App Purchase**.
3. `cd ios && pod install`، ثم `flutter build ipa --release --dart-define-from-file=env/prod.json` وارفع عبر Transporter أو Xcode.
4. في App Store Connect: لقطات الشاشة، الوصف بالعربية، رابط سياسة الخصوصية، بيانات "App Privacy" (البريد، بيانات المتجر المالية — مرتبطة بالحساب، غير مستخدمة للتتبع)، وحساب تجريبي للمراجعين.

## 4) Android

1. أنشئ مفتاح التوقيع:
   ```bash
   keytool -genkey -v -keystore ~/arbahi-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. أنشئ `android/key.properties` (مستثنى من git):
   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/absolute/path/arbahi-upload.jks
   ```
3. `flutter build appbundle --release --dart-define-from-file=env/prod.json` وارفع `build/app/outputs/bundle/release/app-release.aab`.
4. في Play Console: نموذج Data safety، تصنيف المحتوى، سياسة الخصوصية، وحساب تجريبي.
5. أضف بصمة SHA-1/SHA-256 لمفتاح Play App Signing إلى OAuth Client (Android) في Google Cloud.

## 5) متطلبات قانونية

- صفحة سياسة خصوصية وشروط استخدام منشورة (روابطها في `PRIVACY_URL` و`TERMS_URL`) تتوافق مع نظام حماية البيانات الشخصية (PDPL).
- خيار حذف الحساب موجود داخل التطبيق (الإعدادات → حذف الحساب) كما تشترط Apple وGoogle.

## 6) قبل الإصدار

```bash
flutter analyze && flutter test
```
ثم اختبر على أجهزة حقيقية: التسجيل بالبريد/Google/Apple، استعادة كلمة المرور، شراء واستعادة الاشتراك في بيئة Sandbox/الاختبار الداخلي، المساعد الذكي، وتصدير PDF/Excel.
