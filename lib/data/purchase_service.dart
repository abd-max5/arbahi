import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/plan.dart';

class PurchaseOutcome {
  const PurchaseOutcome({required this.plan, this.expiresAt});
  final Plan plan;
  final DateTime? expiresAt;
}

enum PurchaseError { unavailable, productNotFound, cancelled, verification, unknown }

class PurchaseFailure implements Exception {
  const PurchaseFailure(this.code);
  final PurchaseError code;
}

/// الاشتراكات عبر App Store / Google Play (إلزامي للمحتوى الرقمي داخل التطبيقات).
/// التحقق من الإيصال يتم في دالة الخادم verify-purchase التي تحدّث الباقة.
abstract class PurchaseService {
  bool get isDemo;
  Future<PurchaseOutcome> buy(Plan plan);
  Future<PurchaseOutcome?> restore();
  Future<Map<Plan, String>> localizedPrices();
  void dispose();
}

class StorePurchaseService implements PurchaseService {
  StorePurchaseService(this._supabase) {
    _sub = _iap.purchaseStream.listen(_onPurchases, onError: (Object e) {
      _pending?.completeError(const PurchaseFailure(PurchaseError.unknown));
      _pending = null;
    });
  }

  final SupabaseClient _supabase;
  final InAppPurchase _iap = InAppPurchase.instance;
  late final StreamSubscription<List<PurchaseDetails>> _sub;
  Completer<PurchaseOutcome?>? _pending;

  @override
  bool get isDemo => false;

  Future<ProductDetails> _details(Plan plan) async {
    if (!await _iap.isAvailable()) {
      throw const PurchaseFailure(PurchaseError.unavailable);
    }
    final id = Entitlements.storeProductIds[plan]!;
    final res = await _iap.queryProductDetails({id});
    if (res.productDetails.isEmpty) {
      throw const PurchaseFailure(PurchaseError.productNotFound);
    }
    return res.productDetails.first;
  }

  @override
  Future<Map<Plan, String>> localizedPrices() async {
    try {
      if (!await _iap.isAvailable()) return {};
      final res = await _iap.queryProductDetails(
        Entitlements.storeProductIds.values.toSet(),
      );
      return {
        for (final d in res.productDetails)
          Entitlements.storeProductIds.entries
              .firstWhere((e) => e.value == d.id)
              .key: d.price,
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<PurchaseOutcome> buy(Plan plan) async {
    final details = await _details(plan);
    _pending = Completer<PurchaseOutcome?>();
    final ok = await _iap.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: details),
    );
    if (!ok) {
      _pending = null;
      throw const PurchaseFailure(PurchaseError.unknown);
    }
    final r = await _pending!.future;
    if (r == null) throw const PurchaseFailure(PurchaseError.cancelled);
    return r;
  }

  @override
  Future<PurchaseOutcome?> restore() async {
    if (!await _iap.isAvailable()) {
      throw const PurchaseFailure(PurchaseError.unavailable);
    }
    _pending = Completer<PurchaseOutcome?>();
    await _iap.restorePurchases();
    // إن لم توجد مشتريات سابقة لا يصل أي حدث؛ ننتظر مهلة قصيرة.
    return _pending!.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => null,
    );
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.pending:
          continue;
        case PurchaseStatus.canceled:
          _pending?.complete(null);
          _pending = null;
        case PurchaseStatus.error:
          _pending?.completeError(const PurchaseFailure(PurchaseError.unknown));
          _pending = null;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          try {
            final outcome = await _verify(p);
            _pending?.complete(outcome);
          } catch (_) {
            _pending?.completeError(
              const PurchaseFailure(PurchaseError.verification),
            );
          }
          _pending = null;
      }
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
  }

  Future<PurchaseOutcome> _verify(PurchaseDetails p) async {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    final res = await _supabase.functions.invoke(
      'verify-purchase',
      body: {
        'store': isIos ? 'app_store' : 'play_store',
        'productId': p.productID,
        'transactionId': p.purchaseID,
        'verificationData': p.verificationData.serverVerificationData,
      },
    );
    final data = res.data as Map<String, dynamic>;
    return PurchaseOutcome(
      plan: Plan.values.firstWhere(
        (e) => e.name == data['plan'],
        orElse: () => Plan.free,
      ),
      expiresAt: data['expiresAt'] == null
          ? null
          : DateTime.parse(data['expiresAt'] as String),
    );
  }

  @override
  void dispose() => _sub.cancel();
}

/// للوضع التجريبي: ترقية فورية محلية بدون دفع (لا تُستخدم في النسخة التجارية).
class DemoPurchaseService implements PurchaseService {
  @override
  bool get isDemo => true;

  @override
  Future<PurchaseOutcome> buy(Plan plan) async => PurchaseOutcome(
        plan: plan,
        expiresAt: DateTime.now().add(const Duration(days: 30)),
      );

  @override
  Future<PurchaseOutcome?> restore() async => null;

  @override
  Future<Map<Plan, String>> localizedPrices() async => {};

  @override
  void dispose() {}
}
