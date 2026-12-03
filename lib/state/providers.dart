import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/config/env.dart';
import '../data/assistant_service.dart';
import '../data/auth_service.dart';
import '../data/local_repository.dart';
import '../data/purchase_service.dart';
import '../data/repository.dart';
import '../data/supabase_repository.dart';
import '../domain/calculator/profit_calculator.dart';
import '../domain/models/expense.dart';
import '../domain/models/plan.dart';
import '../domain/models/product.dart';
import '../domain/models/sale.dart';
import '../domain/models/store_profile.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// تُستبدل في main() بعد التهيئة.
final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('override in main'),
);

final supabaseClientProvider = Provider<SupabaseClient?>(
  (ref) => Env.hasSupabase ? Supabase.instance.client : null,
);

// ---------------------------------------------------------------- الإعدادات
class AppSettings {
  const AppSettings({required this.locale, required this.themeMode});
  final Locale locale;
  final ThemeMode themeMode;
  bool get isArabic => locale.languageCode == 'ar';
}

class SettingsController extends Notifier<AppSettings> {
  static const _kLang = 'arbahi.settings.lang';
  static const _kTheme = 'arbahi.settings.theme';

  @override
  AppSettings build() {
    final p = ref.watch(sharedPrefsProvider);
    return AppSettings(
      locale: Locale(p.getString(_kLang) ?? 'ar'),
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == p.getString(_kTheme),
        orElse: () => ThemeMode.system,
      ),
    );
  }

  Future<void> setLanguage(String code) async {
    await ref.read(sharedPrefsProvider).setString(_kLang, code);
    state = AppSettings(locale: Locale(code), themeMode: state.themeMode);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await ref.read(sharedPrefsProvider).setString(_kTheme, mode.name);
    state = AppSettings(locale: state.locale, themeMode: mode);
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

// ---------------------------------------------------------------- المصادقة
final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client != null
      ? SupabaseAuthService(client)
      : DemoAuthService(ref.watch(sharedPrefsProvider));
});

final authStateProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authServiceProvider).authChanges(),
);

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final svc = client != null ? StorePurchaseService(client) : DemoPurchaseService();
  ref.onDispose(svc.dispose);
  return svc;
});

final assistantServiceProvider = Provider<AssistantService>(
  (ref) => AssistantService(ref.watch(supabaseClientProvider)),
);

// ---------------------------------------------------------------- البيانات
final repositoryProvider = Provider<ArbahiRepository?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return null;
  final client = ref.watch(supabaseClientProvider);
  final repo = client != null
      ? SupabaseRepository(client, user.id)
      : LocalRepository(ref.watch(sharedPrefsProvider), user.id);
  ref.onDispose(repo.dispose);
  return repo;
});

class StoreController extends AsyncNotifier<StoreData?> {
  StreamSubscription<void>? _remote;

  ArbahiRepository get _repo {
    final r = ref.read(repositoryProvider);
    if (r == null) throw StateError('not signed in');
    return r;
  }

  @override
  Future<StoreData?> build() async {
    final repo = ref.watch(repositoryProvider);
    if (repo == null) return null;
    _remote?.cancel();
    _remote = repo.remoteChanges().listen((_) => _reload());
    ref.onDispose(() => _remote?.cancel());
    var data = await repo.load();
    // تعبئة الاسم من بيانات التسجيل في أول دخول
    final user = ref.read(authStateProvider).value;
    if (data.profile.fullName.isEmpty && (user?.name.isNotEmpty ?? false)) {
      data = data.copyWith(
        profile: data.profile.copyWith(fullName: user!.name),
      );
    }
    return data;
  }

  Future<void> _reload() async {
    final repo = ref.read(repositoryProvider);
    if (repo == null) return;
    state = AsyncData(await repo.load());
  }

  Future<void> refresh() => _reload();

  StoreData get _data => state.value!;

  Entitlements get entitlements =>
      Entitlements.of(_data.profile.effectivePlan(DateTime.now()));

  Future<void> saveProfile(StoreProfile profile) async {
    final saved = await _repo.saveProfile(profile);
    state = AsyncData(_data.copyWith(profile: saved));
  }

  /// ينشئ أو يحدّث منتجاً. يرمي [PlanLimitException] عند تجاوز حد الباقة.
  Future<Product> saveProduct({
    String? id,
    required String name,
    required ProfitInput input,
    String sku = '',
    String category = '',
    String notes = '',
  }) async {
    final now = DateTime.now();
    final existing =
        id == null ? null : _data.products.where((p) => p.id == id).firstOrNull;
    final isNew = existing == null;
    if (isNew && !entitlements.canAddProduct(_data.products.length)) {
      throw const PlanLimitException();
    }
    final product = (existing ??
            Product(
              id: newId(),
              name: name,
              input: input,
              createdAt: now,
              updatedAt: now,
            ))
        .copyWith(
      name: name.trim(),
      input: input.copyWith(productName: name.trim()),
      sku: sku,
      category: category,
      notes: notes,
      updatedAt: now,
    );
    final saved = await _repo.upsertProduct(product, isNew: isNew);
    final list = [
      saved,
      ..._data.products.where((p) => p.id != saved.id),
    ];
    state = AsyncData(_data.copyWith(products: list));
    return saved;
  }

  Future<void> deleteProduct(String id) async {
    await _repo.deleteProduct(id);
    state = AsyncData(
      _data.copyWith(
        products: _data.products.where((p) => p.id != id).toList(),
        sales: [
          for (final s in _data.sales)
            s.productId == id
                ? Sale(
                    id: s.id,
                    productId: null,
                    productName: s.productName,
                    soldAt: s.soldAt,
                    quantity: s.quantity,
                    unitNetRevenue: s.unitNetRevenue,
                    unitCost: s.unitCost,
                    unitCustomerPays: s.unitCustomerPays,
                  )
                : s,
        ],
      ),
    );
  }

  Future<void> recordSale({
    required Product product,
    required int quantity,
    required DateTime date,
  }) async {
    final sale = await _repo.addSale(
      Sale.fromProduct(
        id: newId(),
        product: product,
        quantity: quantity,
        soldAt: date,
      ),
    );
    state = AsyncData(_data.copyWith(sales: [sale, ..._data.sales]));
  }

  Future<void> deleteSale(String id) async {
    await _repo.deleteSale(id);
    state = AsyncData(
      _data.copyWith(sales: _data.sales.where((s) => s.id != id).toList()),
    );
  }

  Future<void> saveExpense(Expense e) async {
    final saved = await _repo.upsertExpense(e);
    state = AsyncData(
      _data.copyWith(
        expenses: [saved, ..._data.expenses.where((x) => x.id != saved.id)]
          ..sort((a, b) => b.spentAt.compareTo(a.spentAt)),
      ),
    );
  }

  Future<void> deleteExpense(String id) async {
    await _repo.deleteExpense(id);
    state = AsyncData(
      _data.copyWith(
        expenses: _data.expenses.where((e) => e.id != id).toList(),
      ),
    );
  }

  /// بعد شراء موثّق: في وضع Supabase تُكتب الباقة من الخادم فنعيد التحميل؛
  /// في الوضع التجريبي نحفظها محلياً.
  Future<void> applyPurchase(PurchaseOutcome o) async {
    if (ref.read(supabaseClientProvider) != null) {
      await _reload();
    } else {
      await saveProfile(
        _data.profile.copyWith(plan: o.plan, planExpiresAt: o.expiresAt),
      );
    }
  }
}

final storeProvider =
    AsyncNotifierProvider<StoreController, StoreData?>(StoreController.new);

final entitlementsProvider = Provider<Entitlements>((ref) {
  final data = ref.watch(storeProvider).value;
  return Entitlements.of(
    data?.profile.effectivePlan(DateTime.now()) ?? Plan.free,
  );
});
