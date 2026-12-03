import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/format.dart';
import '../../state/providers.dart';
import '../common/widgets.dart';

/// تبويب "المزيد": الوصول للمصروفات والمساعد والباقات والإعدادات.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ent = ref.watch(entitlementsProvider);
    final user = ref.watch(authStateProvider).value;
    final profile = ref.watch(storeProvider).value?.profile;
    Widget tile(IconData icon, String key, String route, {String? badge}) => ListTile(
          leading: Icon(icon),
          title: Text(context.tr(key)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badge != null)
                Text(badge, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
              const Icon(Icons.chevron_right),
            ],
          ),
          onTap: () => context.push(route),
        );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('more'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: const ArbahiLogo(size: 48),
              title: Text(profile?.storeName ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(user?.email ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
              trailing: Chip(label: Text(context.tr('plan_${ent.plan.name}'))),
              onTap: () => context.push('/settings/profile'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                tile(Icons.receipt_long_outlined, 'expenses', '/expenses'),
                tile(Icons.auto_awesome_outlined, 'assistant', '/assistant'),
                tile(Icons.compare_arrows_rounded, 'compare_products', '/compare'),
                tile(Icons.workspace_premium_outlined, 'plans', '/subscription', badge: context.tr('plan_${ent.plan.name}')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(child: tile(Icons.settings_outlined, 'settings', '/settings')),
        ],
      ),
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final auth = ref.read(authServiceProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Section(title: context.tr('general'), children: [
            ListTile(
              leading: const Icon(Icons.language),
              title: Text(context.tr('language')),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'ar', label: Text('العربية')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {s.locale.languageCode},
                onSelectionChanged: (v) => ctrl.setLanguage(v.first),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(context.tr('currency')),
              trailing: Text(context.tr('currency_sar')),
            ),
            ListTile(
              leading: const Icon(Icons.dark_mode_outlined),
              title: Text(context.tr('appearance')),
              trailing: DropdownButton<ThemeMode>(
                value: s.themeMode,
                underline: const SizedBox.shrink(),
                onChanged: (m) => ctrl.setThemeMode(m!),
                items: [
                  for (final m in ThemeMode.values)
                    DropdownMenuItem(value: m, child: Text(context.tr('theme_${m.name}'))),
                ],
              ),
            ),
          ]),
          _Section(title: context.tr('account'), children: [
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(context.tr('store_profile')),
              subtitle: Text(context.tr('store_profile_hint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/profile'),
            ),
            if (!auth.isDemo)
              ListTile(
                leading: const Icon(Icons.password_outlined),
                title: Text(context.tr('change_password')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _changePassword(context, ref),
              ),
            ListTile(
              leading: const Icon(Icons.workspace_premium_outlined),
              title: Text(context.tr('subscription_billing')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/subscription'),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(context.tr('sign_out')),
              onTap: () async {
                final ok = await confirmDialog(context, title: context.tr('sign_out'), message: context.tr('sign_out_confirm'));
                if (ok) await auth.signOut();
              },
            ),
          ]),
          _Section(title: context.tr('privacy_security'), children: [
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: Text(context.tr('data_protection')),
              subtitle: Text(context.tr(auth.isDemo ? 'data_protection_demo' : 'data_protection_body')),
            ),
            ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: Text(context.tr('export_backup')),
              subtitle: Text(context.tr('export_backup_hint')),
              onTap: () async {
                final data = ref.read(storeProvider).value;
                if (data == null) return;
                final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data.toBackupJson()));
                final name = 'arbahi-backup-${Fmt.fileStamp(DateTime.now())}.json';
                await SharePlus.instance.share(ShareParams(
                  files: [XFile.fromData(bytes, mimeType: 'application/json', name: name)],
                  fileNameOverrides: [name],
                ));
              },
            ),
            ListTile(
              leading: const Icon(Icons.policy_outlined),
              title: Text(context.tr('privacy_policy')),
              onTap: () => launchUrl(Uri.parse(Env.privacyUrl)),
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever_outlined, color: Colors.red),
              title: Text(context.tr('delete_account'), style: const TextStyle(color: Colors.red)),
              onTap: () async {
                final ok = await confirmDialog(
                  context,
                  title: context.tr('delete_account'),
                  message: context.tr('delete_account_body'),
                  confirm: context.tr('delete'),
                  destructive: true,
                );
                if (!ok) return;
                try {
                  await auth.deleteAccount();
                } catch (_) {
                  if (context.mounted) showSnack(context, context.tr('err_generic'), error: true);
                }
              },
            ),
          ]),
          _Section(title: context.tr('support'), children: [
            ListTile(
              leading: const Icon(Icons.support_agent_outlined),
              title: Text(context.tr('contact_support')),
              subtitle: Text(Env.supportEmail, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
              onTap: () => launchUrl(Uri(scheme: 'mailto', path: Env.supportEmail, query: 'subject=Arbahi')),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(context.tr('about')),
              subtitle: Text('${context.tr('app_name')} · ${context.tr('slogan')} · v1.0.0'),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(context.tr('change_password')),
        content: TextField(
          controller: c,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: context.tr('new_password'), helperText: context.tr('password_rules')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(context.tr('save'))),
        ],
      ),
    );
    final pw = c.text;
    c.dispose();
    if (ok != true || !context.mounted) return;
    if (pw.length < 8 || !RegExp(r'[A-Za-z]').hasMatch(pw) || !RegExp(r'\d').hasMatch(pw)) {
      showSnack(context, context.tr('password_rules'), error: true);
      return;
    }
    try {
      await ref.read(authServiceProvider).updatePassword(pw);
      if (context.mounted) showSnack(context, context.tr('saved'));
    } catch (_) {
      if (context.mounted) showSnack(context, context.tr('err_generic'), error: true);
    }
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary)),
          ),
          Card(child: Column(children: children)),
        ],
      );
}
