import 'package:flutter/material.dart';

import '../../config.dart';
import '../../data/auth_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _Mode { signIn, signUp, reset }

class AuthScreen extends StatefulWidget {
  final AuthService auth;
  const AuthScreen({super.key, required this.auth});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _form = GlobalKey<FormState>();
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  bool _hide = true;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) showSnack(context, AuthService.arabicError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await _run(() async {
      switch (_mode) {
        case _Mode.signIn:
          await widget.auth.signIn(_email.text, _pass.text);
        case _Mode.signUp:
          final needsConfirm = await widget.auth.signUp(
            _email.text,
            _pass.text,
          );
          if (needsConfirm && mounted) {
            showSnack(
              context,
              'أرسلنا رابط التفعيل إلى بريدك. افتحه ثم سجّل الدخول.',
            );
            setState(() => _mode = _Mode.signIn);
          }
        case _Mode.reset:
          await widget.auth.resetPassword(_email.text);
          if (mounted) {
            showSnack(context, 'أرسلنا رابط استعادة كلمة المرور إلى بريدك.');
            setState(() => _mode = _Mode.signIn);
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final title = switch (_mode) {
      _Mode.signIn => 'تسجيل الدخول',
      _Mode.signUp => 'إنشاء حساب',
      _Mode.reset => 'استعادة كلمة المرور',
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: ArbahiLogo(size: 72)),
                    const SizedBox(height: 16),
                    Text(
                      'أرباحي',
                      textAlign: TextAlign.center,
                      style: t.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: t.colorScheme.primary,
                      ),
                    ),
                    Text(
                      'اعرف ربحك الحقيقي، واتخذ قرارك بثقة.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyMedium?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      title,
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'البريد الإلكتروني',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: (v) => (v == null || !v.contains('@'))
                          ? 'أدخل بريداً صحيحاً'
                          : null,
                    ),
                    if (_mode != _Mode.reset) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _pass,
                        obscureText: _hide,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _hide
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(() => _hide = !_hide),
                          ),
                        ),
                        validator: (v) => (v == null || v.length < 6)
                            ? '6 أحرف على الأقل'
                            : null,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                    ],
                    if (_mode == _Mode.signIn)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: () => setState(() => _mode = _Mode.reset),
                          child: const Text('نسيت كلمة المرور؟'),
                        ),
                      )
                    else
                      const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(switch (_mode) {
                              _Mode.signIn => 'دخول',
                              _Mode.signUp => 'إنشاء الحساب',
                              _Mode.reset => 'إرسال رابط الاستعادة',
                            }),
                    ),
                    if (_mode != _Mode.reset && AppConfig.hasSocialSignIn) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text('أو', style: t.textTheme.bodySmall),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      if (AppConfig.googleSignIn) ...[
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _run(widget.auth.google),
                          icon: const Text(
                            'G',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          label: const Text('المتابعة بحساب Google'),
                        ),
                      ],
                      if (AppConfig.appleSignIn) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _run(widget.auth.apple),
                          icon: const Icon(Icons.apple),
                          label: const Text('المتابعة بحساب Apple'),
                        ),
                      ],
                    ],
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: () => setState(
                        () => _mode = _mode == _Mode.signIn
                            ? _Mode.signUp
                            : _Mode.signIn,
                      ),
                      child: Text(
                        _mode == _Mode.signIn
                            ? 'ليس لديك حساب؟ أنشئ حساباً'
                            : 'لديك حساب؟ سجّل الدخول',
                      ),
                    ),
                    if (_mode == _Mode.signUp)
                      Text(
                        'بإنشاء الحساب أنت توافق على شروط الاستخدام وسياسة الخصوصية.',
                        textAlign: TextAlign.center,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: ArbahiColors.green600,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
