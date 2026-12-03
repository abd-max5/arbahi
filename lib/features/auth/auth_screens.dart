import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/auth_service.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

String authErrorText(BuildContext context, Object e) {
  if (e is AuthFailure) {
    return context.tr('auth_err_${e.code.name}');
  }
  return context.tr('auth_err_unknown');
}

bool isValidEmail(String v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final demo = ref.watch(authServiceProvider).isDemo;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => ref
                      .read(settingsProvider.notifier)
                      .setLanguage(context.isAr ? 'en' : 'ar'),
                  child: Text(context.isAr ? 'English' : 'العربية'),
                ),
              ),
              const Spacer(),
              const ArbahiLogo(size: 96),
              const SizedBox(height: 20),
              Text(
                context.tr('app_name'),
                style: t.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: t.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('slogan'),
                style: t.textTheme.titleMedium
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 28),
              ...['welcome_point_1', 'welcome_point_2', 'welcome_point_3'].map(
                (k) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          color: AppColors.success, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(context.tr(k))),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (demo)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    context.tr('demo_mode_note'),
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall
                        ?.copyWith(color: AppColors.warning),
                  ),
                ),
              FilledButton(
                onPressed: () => context.push('/register'),
                child: Text(context.tr('create_account')),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => context.push('/login'),
                child: Text(context.tr('login')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialButtons extends ConsumerWidget {
  const _SocialButtons({required this.onError});
  final ValueChanged<Object> onError;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.read(authServiceProvider);
    return Column(
      children: [
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(context.tr('or_continue_with')),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await auth.signInWithGoogle();
            } catch (e) {
              onError(e);
            }
          },
          icon: const Text('G',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          label: Text(context.tr('continue_google')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await auth.signInWithApple();
            } catch (e) {
              onError(e);
            }
          },
          icon: const Icon(Icons.apple, size: 24),
          label: Text(context.tr('continue_apple')),
        ),
      ],
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(authServiceProvider)
          .signInWithEmail(_email.text, _password.text);
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(context.tr('welcome_back'),
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(context.tr('login_subtitle')),
              const SizedBox(height: 28),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: context.tr('email'),
                  prefixIcon: const Icon(Icons.alternate_email),
                ),
                validator: (v) =>
                    isValidEmail(v ?? '') ? null : context.tr('err_email'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                textDirection: TextDirection.ltr,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: context.tr('password'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) =>
                    (v ?? '').length >= 6 ? null : context.tr('err_password'),
                onFieldSubmitted: (_) => _submit(),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => context.push('/forgot'),
                  child: Text(context.tr('forgot_password')),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : Text(context.tr('login')),
              ),
              const SizedBox(height: 24),
              _SocialButtons(
                onError: (e) =>
                    showSnack(context, authErrorText(context, e), error: true),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => context.pushReplacement('/register'),
                child: Text(context.tr('no_account')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _accepted = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_accepted) {
      showSnack(context, context.tr('accept_terms_required'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final needsConfirm = await ref
          .read(authServiceProvider)
          .signUpWithEmail(_name.text, _email.text, _password.text);
      if (needsConfirm && mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(context.tr('check_email')),
            content: Text(context.tr('confirm_email_sent')),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(c),
                child: Text(context.tr('ok')),
              ),
            ],
          ),
        );
        if (mounted) context.pushReplacement('/login');
      }
    } catch (e) {
      if (mounted) showSnack(context, authErrorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(context.tr('create_account'),
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(context.tr('register_subtitle')),
              const SizedBox(height: 28),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: context.tr('full_name'),
                  prefixIcon: const Icon(Icons.person_outline),
                ),
                validator: (v) => (v ?? '').trim().length >= 2
                    ? null
                    : context.tr('err_required'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: context.tr('email'),
                  prefixIcon: const Icon(Icons.alternate_email),
                ),
                validator: (v) =>
                    isValidEmail(v ?? '') ? null : context.tr('err_email'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: context.tr('password'),
                  helperText: context.tr('password_rules'),
                  prefixIcon: const Icon(Icons.lock_outline),
                ),
                validator: (v) {
                  final s = v ?? '';
                  final strong = s.length >= 8 &&
                      RegExp(r'[A-Za-z]').hasMatch(s) &&
                      RegExp(r'\d').hasMatch(s);
                  return strong ? null : context.tr('password_rules');
                },
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _accepted,
                onChanged: (v) => setState(() => _accepted = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(context.tr('accept_terms')),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : Text(context.tr('create_account')),
              ),
              const SizedBox(height: 24),
              _SocialButtons(
                onError: (e) =>
                    showSnack(context, authErrorText(context, e), error: true),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => context.pushReplacement('/login'),
                child: Text(context.tr('have_account')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('reset_password'))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(
            _sent ? Icons.mark_email_read_outlined : Icons.lock_reset_rounded,
            size: 64,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            context.tr(_sent ? 'reset_sent' : 'reset_subtitle'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          if (!_sent) ...[
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: context.tr('email')),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (!isValidEmail(_email.text)) {
                        showSnack(context, context.tr('err_email'), error: true);
                        return;
                      }
                      setState(() => _busy = true);
                      try {
                        await ref
                            .read(authServiceProvider)
                            .sendPasswordReset(_email.text);
                        setState(() => _sent = true);
                      } catch (e) {
                        if (context.mounted) {
                          showSnack(context, authErrorText(context, e),
                              error: true);
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: Text(context.tr('send_reset_link')),
            ),
          ] else
            OutlinedButton(
              onPressed: () => context.pop(),
              child: Text(context.tr('back_to_login')),
            ),
        ],
      ),
    );
  }
}
