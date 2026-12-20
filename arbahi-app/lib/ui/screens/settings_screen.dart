import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/auth_service.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatelessWidget {
  final AuthService? auth;
  const SettingsScreen({super.key, this.auth});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Card(
            child: ListTile(
              leading: const ArbahiLogo(size: 40),
              title: Text(s.profile?.storeName ?? 'متجري',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.demoMode
                  ? 'وضع تجريبي: البيانات محفوظة على هذا الجهاز'
                  : (auth?.email ?? '')),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editStore(context, s),
            ),
          ),
          const SectionTitle('التفضيلات'),
          Card(
            child: Column(children: [
              SwitchListTile(
                secondary: const Icon(Icons.dark_mode_outlined),
                title: const Text('الوضع الليلي'),
                value: s.themeMode == ThemeMode.dark,
                onChanged: (_) => s.toggleTheme(),
              ),
              const ListTile(
                leading: Icon(Icons.payments_outlined),
                title: Text('العملة'),
                trailing: Text('ريال سعودي (SAR)'),
              ),
              const ListTile(
                leading: Icon(Icons.language),
                title: Text('اللغة'),
                trailing: Text('العربية'),
              ),
            ]),
          ),
          const SectionTitle('الحساب'),
          Card(
            child: Column(children: [
              const ListTile(
                leading: Icon(Icons.workspace_premium_outlined),
                title: Text('الباقة'),
                subtitle: Text('الاشتراكات قادمة في الإصدار القادم'),
                trailing: Text('مجانية'),
              ),
              ListTile(
                leading: const Icon(Icons.support_agent_outlined),
                title: const Text('الدعم الفني'),
                subtitle: const Text('support@arbahi.sa'),
                onTap: () {},
              ),
              if (auth != null)
                ListTile(
                  leading: Icon(Icons.logout, color: t.colorScheme.error),
                  title: Text('تسجيل الخروج',
                      style: TextStyle(color: t.colorScheme.error)),
                  onTap: () => auth!.signOut(),
                ),
            ]),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text('أرباحي 1.0.0 · اعرف ربحك الحقيقي',
                style: t.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  void _editStore(BuildContext context, AppState s) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => const OnboardingScreen(editing: true)));
  }
}
