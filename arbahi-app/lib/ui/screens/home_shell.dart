import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/auth_service.dart';
import '../../state/app_state.dart';
import 'calculator_screen.dart';
import 'dashboard_screen.dart';
import 'products_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  final AuthService? auth;
  const HomeShell({super.key, this.auth});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final pages = [
      DashboardScreen(onAddProduct: () => setState(() => _tab = 1)),
      const CalculatorScreen(asTab: true),
      const ProductsScreen(),
      SettingsScreen(auth: widget.auth),
    ];
    return Scaffold(
      body: Column(children: [
        if (s.demoMode)
          SizedBox(width: double.infinity, child: Material(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
                child: Text(
                    'وضع تجريبي · البيانات محفوظة على هذا الجهاز فقط',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall),
              ),
            ),
          )),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: s.demoMode,
            child: IndexedStack(index: _tab, children: pages),
          ),
        ),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard),
              label: 'الرئيسية'),
          NavigationDestination(
              icon: Icon(Icons.calculate_outlined),
              selectedIcon: Icon(Icons.calculate),
              label: 'الحاسبة'),
          NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'المنتجات'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'الإعدادات'),
        ],
      ),
    );
  }
}
