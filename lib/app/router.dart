import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/strings.dart';
import '../features/assistant/assistant_screen.dart';
import '../features/auth/auth_screens.dart';
import '../features/calculator/calculator_screen.dart';
import '../features/common/widgets.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/products/products_screens.dart';
import '../features/reports/reports_screen.dart';
import '../features/settings/settings_screens.dart';
import '../features/subscription/subscription_screen.dart';
import '../state/providers.dart';

const _authRoutes = {'/welcome', '/login', '/register', '/forgot'};

/// يُعيد بناء التوجيه عند تغيّر حالة الدخول أو تحميل بيانات المتجر.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(authStateProvider, (_, _) => notifyListeners());
    ref.listen(storeProvider, (_, _) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      final loc = state.matchedLocation;
      // نحفظ الوجهة الأصلية أثناء التحميل لنعود إليها بعده
      String toSplash() => loc == '/splash'
          ? state.uri.toString()
          : '/splash?from=${Uri.encodeComponent(state.uri.toString())}';
      String resume() {
        final from = state.uri.queryParameters['from'];
        if (loc == '/splash' && from != null && from.startsWith('/') &&
            !from.startsWith('/splash') && !_authRoutes.contains(Uri.parse(from).path)) {
          return from;
        }
        return '/home';
      }

      if (auth.isLoading) return loc == '/splash' ? null : toSplash();
      final user = auth.value;
      if (user == null) {
        return _authRoutes.contains(loc) ? null : '/welcome';
      }
      final store = ref.read(storeProvider);
      // عند تبديل المستخدم قد تبقى القيمة السابقة (null) أثناء التحميل
      if (store.hasError && store.value == null) {
        return loc == '/error' ? null : '/error';
      }
      final data = store.value;
      if (data == null || data.profile.userId != user.id) {
        return loc == '/splash' ? null : toSplash();
      }
      final onboarded = data.profile.onboarded;
      if (!onboarded) return loc == '/onboarding' ? null : '/onboarding';
      if (_authRoutes.contains(loc) || loc == '/splash' || loc == '/onboarding' || loc == '/error') {
        return resume();
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/error', builder: (_, _) => const _LoadError()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _Shell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const DashboardScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/products', builder: (_, _) => const ProductsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/calculator', builder: (_, _) => const CalculatorScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/reports', builder: (_, _) => const ReportsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/more', builder: (_, _) => const MoreScreen())]),
        ],
      ),
      GoRoute(path: '/products/new', builder: (_, _) => const CalculatorScreen(asNewProduct: true)),
      GoRoute(
        path: '/products/:id',
        builder: (_, s) => ProductDetailScreen(productId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/products/:id/edit',
        builder: (_, s) => CalculatorScreen(productId: s.pathParameters['id']),
      ),
      GoRoute(path: '/compare', builder: (_, _) => const CompareScreen()),
      GoRoute(
        path: '/expenses',
        builder: (_, s) => ExpensesScreen(openAdd: s.uri.queryParameters['add'] == '1'),
      ),
      GoRoute(path: '/assistant', builder: (_, _) => const AssistantScreen()),
      GoRoute(path: '/subscription', builder: (_, _) => const SubscriptionScreen()),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/settings/profile', builder: (_, _) => const OnboardingScreen(editMode: true)),
    ],
  );
});

class _Shell extends StatelessWidget {
  const _Shell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.space_dashboard_outlined), selectedIcon: const Icon(Icons.space_dashboard), label: context.tr('home')),
          NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), selectedIcon: const Icon(Icons.inventory_2), label: context.tr('products')),
          NavigationDestination(icon: const Icon(Icons.calculate_outlined), selectedIcon: const Icon(Icons.calculate), label: context.tr('calculator')),
          NavigationDestination(icon: const Icon(Icons.bar_chart_outlined), selectedIcon: const Icon(Icons.bar_chart), label: context.tr('reports')),
          NavigationDestination(icon: const Icon(Icons.menu_rounded), label: context.tr('more')),
        ],
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(child: ArbahiLogo(size: 88)),
      );
}

class _LoadError extends ConsumerWidget {
  const _LoadError();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        body: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: context.tr('load_error'),
          subtitle: context.tr('load_error_body'),
          action: context.tr('retry'),
          onAction: () => ref.invalidate(storeProvider),
        ),
      );
}
