import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';

enum SupportItem {
  coffee('support_usd_1', '커피 한 잔', 1500),
  gukbap('support_gukbap', '국밥 한 그릇', 10000);

  const SupportItem(this.id, this.name, this.won);
  final String id;
  final String name;
  final int won;
}

final _items = {for (final item in SupportItem.values) item.id: item};

abstract class SupportStore {
  bool get supported;
  Stream<List<PurchaseDetails>> get purchases;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> query();
  Future<bool> buy(ProductDetails product);
  Future<List<PurchaseDetails>> recover();
  Future<void> complete(PurchaseDetails purchase);
}

class GooglePlaySupportStore implements SupportStore {
  InAppPurchase get _store => InAppPurchase.instance;
  @override
  bool get supported => !kIsWeb && Platform.isAndroid;
  @override
  Stream<List<PurchaseDetails>> get purchases => _store.purchaseStream;
  @override
  Future<bool> isAvailable() => _store.isAvailable();
  @override
  Future<ProductDetailsResponse> query() =>
      _store.queryProductDetails(_items.keys.toSet());
  @override
  Future<bool> buy(ProductDetails product) => _store.buyConsumable(
    purchaseParam: PurchaseParam(productDetails: product),
    autoConsume: false,
  );
  @override
  Future<List<PurchaseDetails>> recover() async {
    final response = await _store
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
        .queryPastPurchases();
    if (response.error != null) throw StateError('Purchase query failed');
    return response.pastPurchases;
  }

  @override
  Future<void> complete(PurchaseDetails purchase) async {
    if (purchase.status == PurchaseStatus.purchased ||
        purchase.status == PurchaseStatus.restored) {
      // Consumption also acknowledges a Play one-time purchase. Handle restored
      // unfinished purchases as well, so an app restart cannot leave it owned.
      final result = await _store
          .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
          .consumePurchase(purchase);
      if (result.responseCode != BillingResponse.ok) {
        throw StateError('Support purchase consumption failed');
      }
    } else if (purchase.pendingCompletePurchase) {
      await _store.completePurchase(purchase);
    }
  }
}

/// App-scoped so closing the support page never drops a payment update.
/// No study entitlements or verified payment ledger are created locally.
class SupportPurchase extends ChangeNotifier {
  SupportPurchase(this.store) {
    if (store.supported) {
      _subscription = store.purchases.listen(
        (events) {
          _events = _events.then((_) => _handle(events));
        },
        onError: (Object error) {
          busy = false;
          _products.clear();
          message = '결제 상태를 확인하지 못했습니다. 잠시 후 다시 확인해 주세요.';
          _notify();
        },
      );
      unawaited(load());
    }
  }

  final SupportStore store;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  Future<void> _events = Future.value();
  final Map<String, PurchaseDetails> _unfinished = {};
  final Set<String> _finished = {};
  bool _disposed = false;
  bool loading = false;
  bool busy = false;
  final Map<SupportItem, ProductDetails> _products = {};
  final Set<String> _pending = {};
  String? price(SupportItem item) => _products[item]?.price;
  String? message;
  bool canBuy(SupportItem item) =>
      !loading &&
      !busy &&
      _unfinished.isEmpty &&
      _pending.isEmpty &&
      _products.containsKey(item);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    _products.clear();
    message = null;
    _notify();
    try {
      // Retry acknowledgement before permitting a second payment.
      await _events;
      await _handle(_unfinished.values.toList());
      if (_unfinished.isNotEmpty) return;
      if (!store.supported || !await store.isAvailable()) {
        message =
            'Google Play 결제를 사용할 수 없습니다. Google Play 설치 및 연결 상태를 확인해 주세요.';
        return;
      }
      final recovered = await store.recover();
      _events = _events.then((_) => _handle(recovered));
      await _events;
      if (_unfinished.isNotEmpty) return;
      final response = await store.query();
      if (response.error != null) {
        message = '후원 상품을 불러오지 못했습니다. 잠시 후 다시 확인해 주세요.';
        return;
      }
      for (final item in response.productDetails) {
        final option = _items[item.id];
        // Reject stale Play prices during a catalog update.
        if (option != null &&
            item.currencyCode == 'KRW' &&
            item.rawPrice == option.won) {
          _products[option] = item;
        }
      }
      if (_products.isEmpty && message == null) {
        message = '후원 상품을 준비 중입니다. 현재는 결제할 수 없습니다.';
      }
    } catch (_) {
      message = 'Google Play에 연결하지 못했습니다. 잠시 후 다시 확인해 주세요.';
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> buy(SupportItem item) async {
    if (!canBuy(item)) return;
    busy = true;
    message = null;
    _notify();
    try {
      if (!await store.buy(_products[item]!)) {
        busy = false;
        message = '결제 창을 열지 못했습니다. 다시 시도해 주세요.';
      }
    } catch (_) {
      busy = false;
      message = '결제를 시작하지 못했습니다. 다시 시도해 주세요.';
    }
    _notify();
  }

  Future<void> _handle(List<PurchaseDetails> events) async {
    for (final purchase in events) {
      if (!_items.containsKey(purchase.productID)) continue;
      // Play recommends purchaseToken: order IDs can be absent or reused for
      // different purchase processing events. Never log or persist this value.
      final key = purchase.verificationData.serverVerificationData.isNotEmpty
          ? purchase.verificationData.serverVerificationData
          : purchase.purchaseID ?? '';
      if (key.isNotEmpty && _finished.contains(key)) continue;
      if (purchase.status == PurchaseStatus.pending) {
        _pending.add(purchase.productID);
        busy = true;
        message = '결제 확인을 기다리고 있습니다. Google Play에서 진행 상태를 확인해 주세요.';
        _notify();
        continue;
      }
      _pending.remove(purchase.productID);
      try {
        if (purchase.pendingCompletePurchase ||
            purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored) {
          _unfinished[key] = purchase;
          await store.complete(purchase);
        }
        _unfinished.remove(key);
        if (key.isNotEmpty &&
            (purchase.status == PurchaseStatus.purchased ||
                purchase.status == PurchaseStatus.restored)) {
          _finished.add(key);
        }
        busy = _pending.isNotEmpty;
        message = switch (purchase.status) {
          PurchaseStatus.purchased || PurchaseStatus.restored =>
            '후원해 주셔서 감사합니다. 보내주신 후원금은 운영비에 소중히 사용하겠습니다.',
          PurchaseStatus.canceled => '결제를 취소했습니다.',
          _ => '결제를 완료하지 못했습니다. Google Play 주문 내역을 확인해 주세요.',
        };
      } catch (_) {
        busy = false;
        message = '결제 마무리를 확인하지 못했습니다. 추가 결제 전에 다시 확인해 주세요.';
      }
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
