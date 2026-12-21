# 🚀 رفع خادم رفيق السفر على الإنترنت

## ✅ النسخة المرفوعة حالياً (Supabase + GitHub Pages)

| الجزء | المكان |
|---|---|
| الخادم (واجهة `/api`) | دالة Supabase `rafiq` في مشروع **rafiq** (منطقة مومباي): `https://ctzemddlqhtezkuxiixx.supabase.co/functions/v1/rafiq` |
| قاعدة البيانات | جداول `rafiq_trips` و`rafiq_status` و`rafiq_alerts` و`rafiq_rate` في نفس المشروع |
| صفحة الأهل ونسخة الويب | GitHub Pages: `https://abd-max5.github.io/arbahi/rafiq/` |
| تطبيق الجوال | متصل بالخادم أعلاه افتراضياً (`rafiq-app/src/config.ts`) |

الكود في المستودع:
- منطق الدالة: `supabase/functions/rafiq/handler.ts`، ومُختبر في `test/edge.test.mjs`.
- ربطها بقاعدة البيانات: `supabase/functions/rafiq/index.ts`.
- جداول قاعدة البيانات: `supabase/migrations/`.
- نشر صفحات الويب: `.github/workflows/rafiq-pages.yml`.

### تفعيل GitHub Pages (مرة واحدة)
افتح المستودع على GitHub، ثم **Settings ← Pages**، واختر في **Source** خيار **GitHub Actions**.

بعدها أي تعديل على `rafiq/public` في الفرع الرئيسي ينشر الصفحات تلقائياً. لنشرها أول مرة يدوياً: **Actions ← Rafiq Pages ← Run workflow**.

### تحديث الدالة بعد تعديل الكود
```bash
npx supabase login
npx supabase functions deploy rafiq --project-ref ctzemddlqhtezkuxiixx --no-verify-jwt --workdir rafiq
```
الخيار `--no-verify-jwt` مطلوب: الدالة تتحقق بنفسها بمفاتيح الرحلة، وصفحة الأهل تفتح بدون تسجيل دخول.

### الإرسال التلقائي عبر Twilio
افتح Supabase، ثم مشروع **rafiq ← Edge Functions ← Secrets**، وأضف:
- `TWILIO_ACCOUNT_SID`
- `TWILIO_AUTH_TOKEN`
- `TWILIO_FROM`
- `ALLOWED_PREFIXES` (اختياري؛ الافتراضي أرقام دول الخليج)

الأسرار تُطبَّق على الدالة مباشرة بدون إعادة نشر. إعداد حساب Twilio نفسه مشروح تحت في «إعداد Twilio للإرسال التلقائي».

### حدود الخطة المجانية في Supabase
- **التوقف عند عدم الاستخدام:** المشروع المجاني يتوقف إذا ما استُخدم أسبوعاً كاملاً. قبل السفر افتح لوحة Supabase وتأكد إن مشروع **rafiq** شغّال (Restore إذا كان متوقفاً). للاستخدام الدائم أو لأكثر من عائلة، رقِّ المشروع لخطة Pro.
- **الحد الشهري:** 500 ألف طلب للدوال في الشهر. المسافر يرسل حالته كل 30 ثانية (حوالي 86 ألف طلب لكل شهر سفر)، فالحد يكفي عدة مسافرين.
- **التنظيف التلقائي:** عبر pg_cron كل ساعة، يحذف الرحلات المتروكة 30 يوماً، وسجل المواقع الأقدم من 3 أيام.

---

## طرق بديلة: تشغيل خادم Node بنفسك
`server.js` يقدّم نفس الواجهة ونفس الصفحات من مكان واحد، بدون Supabase.

## الطريقة 1: Render.com (الأسهل، بدون أوامر)
1. ادخل [render.com](https://render.com) وسجّل بحساب GitHub.
2. اضغط **New ← Blueprint** واختر هذا المستودع. Render يقرأ ملف `render.yaml` ويجهّز كل شيء.
3. عبّئ متغيرات Twilio إذا تبي الإرسال التلقائي (شرحها تحت)، أو اتركها فاضية.
4. بعد النشر يعطيك عنواناً مثل `https://rafiq-safar.onrender.com`.

> الخطة المجانية في Render تمسح البيانات عند كل إعادة تشغيل وتنام إذا ما فيه استخدام، فالملف يستخدم خطة **Starter** (حوالي 7 دولار شهرياً) مع قرص دائم.

## الطريقة 2: Fly.io (منطقة قريبة وسعر منخفض)
```bash
cd rafiq
fly launch --no-deploy          # اختر اسماً للتطبيق
fly volumes create rafiq_data --size 1
fly secrets set TWILIO_ACCOUNT_SID=... TWILIO_AUTH_TOKEN=... TWILIO_FROM=+1XXXXXXXXXX
fly deploy
```

## الطريقة 3: خادم خاص (VPS) مع Docker
```bash
cd rafiq
docker build -t rafiq .
docker run -d --name rafiq --restart unless-stopped -p 127.0.0.1:8080:8080 \
  -v rafiq-data:/data --env-file .env rafiq
```
بعدها ضع أمامه خادماً يوفّر HTTPS، مثل Caddy (يجيب الشهادة تلقائياً). ملف `/etc/caddy/Caddyfile`:
```
rafiq.example.com {
    reverse_proxy 127.0.0.1:8080
}
```

> **HTTPS إلزامي**: المتصفح لا يسمح بالموقع ولا بالبلوتوث بدونه، وتطبيق الآيفون يرفض الاتصال بعنوان http.

---

## الإعدادات (متغيرات البيئة)
| المتغير | الافتراضي | الشرح |
|---|---|---|
| `PORT` | `8080` | المنفذ |
| `DATA_DIR` | `./data` (وفي Docker `/data`) | مكان حفظ ملف الرحلات |
| `TRUST_PROXY` | `0` (وفي Docker `1`) | اجعلها `1` إذا الخادم خلف منصة استضافة أو Caddy/Nginx |
| `TRIP_TTL_DAYS` | `30` | تُحذف الرحلات اللي ما تحدّثت هذه المدة |
| `TWILIO_ACCOUNT_SID` / `TWILIO_AUTH_TOKEN` | — | بيانات حساب Twilio |
| `TWILIO_FROM` | — | رقم Twilio المرسل |
| `ALLOWED_PREFIXES` | أرقام دول الخليج | الإرسال التلقائي فقط لأرقام تبدأ بهذه الرموز |

للتشغيل على جهازك مع ملف إعدادات: `cp .env.example .env` ثم `npm run dev`.

## إعداد Twilio للإرسال التلقائي
1. افتح حساباً في [twilio.com](https://www.twilio.com) واشترِ رقماً يرسل SMS.
2. من **Messaging ← Settings ← Geo permissions** فعّل الإرسال لدول الخليج فقط (أو الدول اللي فيها أهلك).
3. ضع حداً للصرف الشهري في **Billing**.
4. أضف `TWILIO_ACCOUNT_SID` و`TWILIO_AUTH_TOKEN` و`TWILIO_FROM` في إعدادات الاستضافة.

**ملاحظات مهمة عن الرسائل:**
- **SMS هو الأضمن**. واتساب عن طريق Twilio يحتاج قالب رسالة معتمد من Meta للرسائل اللي تبدأها أنت، فبدون قالب ممكن ما توصل الرسالة.
- **السعودية والإمارات** تشترطان تسجيل «اسم المرسل» قبل إرسال SMS، ومن غير التسجيل ممكن تُحجب الرسائل. راجع متطلبات Twilio لكل دولة.

## ربط التطبيقات بالخادم
التطبيقان مربوطان افتراضياً بخادم Supabase المرفوع. إذا رفعت خادم Node بنفسك:
- **نسخة الويب**: افتح عنوان الخادم نفسه (`https://rafiq.example.com`)، فهي مرتبطة تلقائياً.
- **تطبيق الجوال**: اكتب العنوان في «بياناتي وأهلي ← خادم المتابعة»، أو ضعه وقت البناء حتى يكون جاهزاً لكل المستخدمين:
  ```bash
  cd rafiq-app
  EXPO_PUBLIC_SERVER_URL=https://rafiq.example.com npx eas-cli@latest build --profile preview --platform android
  ```

## الحماية والخصوصية
- **رابطان منفصلان بمفتاحين عشوائيين**: رابط الأهل للقراءة فقط، ومفتاح المسافر للتحديث.
- **أرقام الأهل تُثبَّت عند بدء الرحلة**: التنبيه لا يُرسل إلا لها، ولا تظهر في صفحة الأهل.
- **حدود للطلبات**:
  - 20 رحلة جديدة في الساعة لكل عنوان IP
  - 6 تنبيهات في الساعة لكل رحلة
  - 60 تحديثاً كل 5 دقائق لكل رحلة
- **حذف البيانات**: تُحذف بيانات الرحلة من الخادم عند إنهائها، أو تلقائياً بعد 30 يوماً من آخر تحديث.
- **رؤوس أمان**: CSP، و`Referrer-Policy: no-referrer` (حتى لا يتسرّب رابط الأهل لمواقع ثانية)، وHSTS.
- **المفاتيح في Supabase**: تُخزَّن مُجزّأة (SHA-256) فقط، والجداول مقفلة بـ RLS فلا يصل لها إلا الخادم.
- **الفحص الصحي**: `GET /healthz`.
- **الاختبارات**: `npm test` (خادم Node ومنطق دالة Supabase).

## حدود خادم Node
- **ملف واحد للبيانات**: يكفي لآلاف الرحلات على خادم واحد. إذا كبر الاستخدام أو احتجت أكثر من نسخة من الخادم، انقل التخزين لقاعدة بيانات مثل PostgreSQL.
- **النسخ الاحتياطي**: احتفظ بنسخة من مجلد `/data` إذا تبي سجل الرحلات.
