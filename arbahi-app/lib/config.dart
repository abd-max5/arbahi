/// إعدادات التشغيل. تُمرَّر عند البناء:
///   flutter run --dart-define-from-file=config/supabase.json
/// (SUPABASE_ANON_KEY يقبل المفتاح العام sb_publishable_... أو مفتاح anon القديم)
/// بدونها يعمل التطبيق في "الوضع التجريبي" وتُحفظ البيانات على الجهاز فقط.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const authRedirect = 'sa.arbahi://login-callback';

  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
