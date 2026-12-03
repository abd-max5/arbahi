import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/config/env.dart';

class AppUser {
  const AppUser({required this.id, required this.email, this.name = ''});
  final String id;
  final String email;
  final String name;
}

enum AuthErrorCode {
  invalidCredentials,
  emailInUse,
  weakPassword,
  network,
  cancelled,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.code, [this.message]);
  final AuthErrorCode code;
  final String? message;
  @override
  String toString() => 'AuthFailure($code, $message)';
}

abstract class AuthService {
  bool get isDemo;
  AppUser? get currentUser;
  Stream<AppUser?> authChanges();

  Future<void> signInWithEmail(String email, String password);

  /// يُرجع true إذا تطلب الحساب تأكيد البريد قبل الدخول.
  Future<bool> signUpWithEmail(String name, String email, String password);
  Future<void> signInWithGoogle();
  Future<void> signInWithApple();
  Future<void> sendPasswordReset(String email);
  Future<void> updatePassword(String newPassword);
  Future<void> signOut();
  Future<void> deleteAccount();
}

// --------------------------------------------------------------------------
// Supabase
// --------------------------------------------------------------------------

/// تخزين جلسة Supabase في Keychain (iOS) و EncryptedSharedPreferences (Android)
/// بدلاً من SharedPreferences العادية.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage();
  static const _key = 'arbahi.supabase.session';
  final _storage = const FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await _storage.read(key: _key)) != null;

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _key, value: persistSessionString);
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._client);
  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  AppUser? _map(User? u) => u == null
      ? null
      : AppUser(
          id: u.id,
          email: u.email ?? '',
          name: (u.userMetadata?['full_name'] as String?) ?? '',
        );

  @override
  bool get isDemo => false;

  @override
  AppUser? get currentUser => _map(_auth.currentUser);

  @override
  Stream<AppUser?> authChanges() async* {
    yield currentUser;
    yield* _auth.onAuthStateChange.map((s) => _map(s.session?.user));
  }

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('invalid login')) {
        throw AuthFailure(AuthErrorCode.invalidCredentials, e.message);
      }
      if (msg.contains('already registered') || msg.contains('already exists')) {
        throw AuthFailure(AuthErrorCode.emailInUse, e.message);
      }
      if (msg.contains('password')) {
        throw AuthFailure(AuthErrorCode.weakPassword, e.message);
      }
      throw AuthFailure(AuthErrorCode.unknown, e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure(AuthErrorCode.network, e.toString());
    }
  }

  @override
  Future<void> signInWithEmail(String email, String password) => _guard(
        () => _auth.signInWithPassword(email: email.trim(), password: password),
      );

  @override
  Future<bool> signUpWithEmail(String name, String email, String password) =>
      _guard(() async {
        final res = await _auth.signUp(
          email: email.trim(),
          password: password,
          data: {'full_name': name.trim()},
          emailRedirectTo: Env.authRedirect,
        );
        return res.session == null;
      });

  @override
  Future<void> signInWithGoogle() => _guard(
        () => _auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: Env.authRedirect,
          authScreenLaunchMode: LaunchMode.externalApplication,
        ),
      );

  @override
  Future<void> signInWithApple() => _guard(
        () => _auth.signInWithOAuth(
          OAuthProvider.apple,
          redirectTo: Env.authRedirect,
          authScreenLaunchMode: LaunchMode.externalApplication,
        ),
      );

  @override
  Future<void> sendPasswordReset(String email) => _guard(
        () => _auth.resetPasswordForEmail(
          email.trim(),
          redirectTo: Env.authRedirect,
        ),
      );

  @override
  Future<void> updatePassword(String newPassword) =>
      _guard(() => _auth.updateUser(UserAttributes(password: newPassword)));

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> deleteAccount() async {
    await _client.rpc('delete_my_account');
    await _auth.signOut();
  }
}

// --------------------------------------------------------------------------
// الوضع التجريبي المحلي (بدون خادم)
// --------------------------------------------------------------------------

/// مصادقة محلية للتجربة والعرض فقط: البيانات تبقى على الجهاز،
/// ولا تُستخدم في النسخة التجارية (تُفعّل تلقائياً عند غياب إعدادات Supabase).
class DemoAuthService implements AuthService {
  DemoAuthService(this._prefs) {
    final raw = _prefs.getString(_key);
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _user = AppUser(
        id: j['id'] as String,
        email: j['email'] as String,
        name: j['name'] as String? ?? '',
      );
    }
  }

  static const _key = 'arbahi.demo.session';
  final SharedPreferences _prefs;
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  String _idFor(String email) =>
      const Uuid().v5(Namespace.url.value, 'arbahi-demo:${email.toLowerCase()}');

  Future<void> _set(AppUser? u) async {
    _user = u;
    if (u == null) {
      await _prefs.remove(_key);
    } else {
      await _prefs.setString(
        _key,
        jsonEncode({'id': u.id, 'email': u.email, 'name': u.name}),
      );
    }
    _controller.add(u);
  }

  @override
  bool get isDemo => true;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> authChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  Future<void> signInWithEmail(String email, String password) async {
    if (!email.contains('@') || password.length < 6) {
      throw const AuthFailure(AuthErrorCode.invalidCredentials);
    }
    await _set(AppUser(id: _idFor(email), email: email.trim()));
  }

  @override
  Future<bool> signUpWithEmail(String name, String email, String password) async {
    if (password.length < 8) throw const AuthFailure(AuthErrorCode.weakPassword);
    await _set(AppUser(id: _idFor(email), email: email.trim(), name: name));
    return false;
  }

  @override
  Future<void> signInWithGoogle() =>
      _set(AppUser(id: _idFor('google-demo'), email: 'demo@google'));

  @override
  Future<void> signInWithApple() =>
      _set(AppUser(id: _idFor('apple-demo'), email: 'demo@apple'));

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() => _set(null);

  @override
  Future<void> deleteAccount() async {
    final id = _user?.id;
    if (id != null) {
      for (final k in _prefs.getKeys().where((k) => k.startsWith('arbahi.$id.'))) {
        await _prefs.remove(k);
      }
    }
    await _set(null);
  }
}
