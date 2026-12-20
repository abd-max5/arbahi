/// إعدادات التشغيل. تُمرَّر عند البناء:
///   flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
/// بدونها يعمل التطبيق في "الوضع التجريبي" وتُحفظ البيانات على الجهاز فقط.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const authRedirect = 'sa.arbahi://login-callback';

  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
