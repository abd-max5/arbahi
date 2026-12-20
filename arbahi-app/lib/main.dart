import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/auth_service.dart';
import 'data/local_repository.dart';
import 'data/supabase_repository.dart';
import 'state/app_state.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AuthService? auth;
  if (AppConfig.hasBackend) {
    await Supabase.initialize(
        url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
    auth = AuthService(Supabase.instance.client.auth);
  }
  runApp(ArbahiApp(auth: auth));
}

class ArbahiApp extends StatefulWidget {
  final AuthService? auth;
  const ArbahiApp({super.key, this.auth});
  @override
  State<ArbahiApp> createState() => _ArbahiAppState();
}

class _ArbahiAppState extends State<ArbahiApp> {
  AppState? _state;
  StreamSubscription? _sub;
  ThemeMode _theme = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    final auth = widget.auth;
    if (auth == null) {
      _open(AppState(LocalRepository(), demoMode: true));
    } else {
      if (auth.isSignedIn) _openRemote();
      _sub = auth.changes.listen((e) {
        if (e.event == AuthChangeEvent.signedIn && _state == null) {
          _openRemote();
        } else if (e.event == AuthChangeEvent.signedOut) {
          setState(() => _state = null);
        }
      });
    }
  }

  void _openRemote() => _open(AppState(
      SupabaseRepository(Supabase.instance.client),
      demoMode: false));

  void _open(AppState s) {
    s.themeMode = _theme;
    s.addListener(() {
      if (s.themeMode != _theme) setState(() => _theme = s.themeMode);
    });
    setState(() => _state = s);
    s.load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    Widget home;
    if (s == null) {
      home = AuthScreen(auth: widget.auth!);
    } else {
      home = ChangeNotifierProvider.value(
        value: s,
        child: Consumer<AppState>(builder: (context, st, _) {
          if (st.loading) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (st.error != null) {
            return Scaffold(
              body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(st.error!),
                  const SizedBox(height: 12),
                  FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
                      onPressed: st.load,
                      child: const Text('إعادة المحاولة')),
                ]),
              ),
            );
          }
          if (st.profile == null) return const OnboardingScreen();
          return HomeShell(auth: widget.auth);
        }),
      );
    }
    final app = MaterialApp(
      title: 'أرباحي',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: _theme,
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );
    // يتيح لشاشات الإعدادات وما بعدها الوصول للحالة حتى عبر Navigator.push
    return s == null ? app : ChangeNotifierProvider.value(value: s, child: app);
  }
}
