import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// تسجيل الدخول عبر Supabase Auth (بريد، Google، Apple، استعادة كلمة المرور).
class AuthService {
  final GoTrueClient auth;
  AuthService(this.auth);

  bool get isSignedIn => auth.currentSession != null;
  String? get email => auth.currentUser?.email;
  Stream<AuthState> get changes => auth.onAuthStateChange;

  Future<void> signIn(String email, String password) =>
      auth.signInWithPassword(email: email.trim(), password: password);

  /// يرجع true إذا احتاج المستخدم لتأكيد بريده.
  Future<bool> signUp(String email, String password) async {
    final r = await auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: AppConfig.authRedirect);
    return r.session == null;
  }

  Future<void> resetPassword(String email) => auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: AppConfig.authRedirect);

  Future<void> google() => auth.signInWithOAuth(OAuthProvider.google,
      redirectTo: AppConfig.authRedirect);

  Future<void> apple() => auth.signInWithOAuth(OAuthProvider.apple,
      redirectTo: AppConfig.authRedirect);

  Future<void> signOut() => auth.signOut();

  static String arabicError(Object e) {
    final m = e is AuthException ? e.message.toLowerCase() : e.toString();
    if (m.contains('invalid login')) return 'البريد أو كلمة المرور غير صحيحة';
    if (m.contains('already registered')) return 'هذا البريد مسجل مسبقاً';
    if (m.contains('password')) return 'كلمة المرور يجب أن تكون 6 أحرف على الأقل';
    if (m.contains('email')) return 'تحقق من البريد الإلكتروني';
    if (m.contains('network') || m.contains('socket')) {
      return 'تعذر الاتصال بالإنترنت';
    }
    return 'حدث خطأ، حاول مرة أخرى';
  }
}
