/// إعدادات التشغيل. تُمرَّر عند البناء:
///   flutter run --dart-define-from-file=config/supabase.json
/// (SUPABASE_ANON_KEY يقبل المفتاح العام sb_publishable_... أو مفتاح anon القديم)
/// بدونها يعمل التطبيق في "الوضع التجريبي" وتُحفظ البيانات على الجهاز فقط.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const authRedirect = 'sa.arbahi://login-callback';

  /// أزرار الدخول بـ Google و Apple مخفية حتى تُفعَّل مفاتيحها في لوحة Supabase.
  /// فعّلها بإضافة "GOOGLE_SIGN_IN": "true" أو "APPLE_SIGN_IN": "true" في config/supabase.json
  static const googleSignIn = bool.fromEnvironment('GOOGLE_SIGN_IN');
  static const appleSignIn = bool.fromEnvironment('APPLE_SIGN_IN');
  static bool get hasSocialSignIn => googleSignIn || appleSignIn;

  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
