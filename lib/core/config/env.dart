/// إعدادات البناء. تُمرَّر عند البناء:
///   flutter build appbundle --dart-define-from-file=env/prod.json
/// إذا لم تُمرَّر قيم Supabase يعمل التطبيق في "الوضع التجريبي المحلي"
/// (البيانات على الجهاز فقط) — مفيد للتطوير والعرض.
class Env {
  const Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get hasSupabase =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// رابط العودة بعد تسجيل الدخول بـ Google/Apple (مسجّل في Android/iOS).
  static const authRedirect = 'sa.arbahi.app://login-callback';

  static const supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'support@arbahi.app',
  );
  static const privacyUrl = String.fromEnvironment(
    'PRIVACY_URL',
    defaultValue: 'https://arbahi.app/privacy',
  );
  static const termsUrl = String.fromEnvironment(
    'TERMS_URL',
    defaultValue: 'https://arbahi.app/terms',
  );
}
