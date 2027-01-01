import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:gongbu_mobile/support_page.dart';
import 'package:gongbu_mobile/support_purchase.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'study_test.dart' show MemoryStorage;

class FakeSupportStore implements SupportStore {
  final updates = StreamController<List<PurchaseDetails>>.broadcast(sync: true);
  @override
  bool supported = true;
  bool available = true;
  bool missing = false;
  bool failQuery = false;
  bool failComplete = false;
  bool opens = true;
  int buys = 0;
  int completions = 0;
  List<PurchaseDetails> recovered = [];
  String? bought;
  final soup = ProductDetails(
    id: SupportItem.gukbap.id,
    title: '국밥 한 그릇',
    description: '운영비 후원',
    price: '₩10,000',
    rawPrice: 10000,
    currencyCode: 'KRW',
  );
  late List<ProductDetails> items = [soup, item];
  final item = ProductDetails(
    id: SupportItem.coffee.id,
    title: '커피 한 잔',
    description: '운영비 후원',
    price: '₩1,500',
    rawPrice: 1500,
    currencyCode: 'KRW',
  );
  @override
  Stream<List<PurchaseDetails>> get purchases => updates.stream;
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<ProductDetailsResponse> query() async {
    if (failQuery) throw StateError('offline');
    return ProductDetailsResponse(
      productDetails: missing ? [] : items,
      notFoundIDs: missing ? [SupportItem.coffee.id] : [],
    );
  }

  @override
  Future<bool> buy(ProductDetails product) async {
    bought = product.id;
    buys++;
    return opens;
  }

  @override
  Future<List<PurchaseDetails>> recover() async => recovered;
  @override
  Future<void> complete(PurchaseDetails purchase) async {
    if (failComplete) throw StateError('connection lost');
    completions++;
  }
}

PurchaseDetails event(
  PurchaseStatus status, {
  String? id,
  String? orderId = 'order-1',
  String token = '',
}) => PurchaseDetails(
  purchaseID: orderId,
  productID: id ?? SupportItem.coffee.id,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: token,
    source: 'google_play',
  ),
  transactionDate: null,
  status: status,
);

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  late FakeSupportStore store;
  late SupportPurchase purchase;

  setUp(() async {
    store = FakeSupportStore();
    purchase = SupportPurchase(store);
    await settle();
  });
  tearDown(() async {
    purchase.dispose();
    await store.updates.close();
  });

  test(
    'localized product, duplicate tap, pending and purchased lifecycle',
    () async {
      expect(purchase.price(SupportItem.coffee), '₩1,500');
      await Future.wait([
        purchase.buy(SupportItem.coffee),
        purchase.buy(SupportItem.gukbap),
      ]);
      expect(store.buys, 1);
      expect(store.bought, SupportItem.coffee.id);
      store.updates.add([event(PurchaseStatus.pending)]);
      await settle();
      expect(purchase.canBuy(SupportItem.coffee), isFalse);
      expect(store.completions, 0);
      store.updates.add([event(PurchaseStatus.purchased)]);
      await settle();
      expect(store.completions, 1);
      expect(purchase.message, contains('운영비에 소중히'));
      expect(purchase.canBuy(SupportItem.coffee), isTrue);
      store.updates.add([event(PurchaseStatus.purchased)]);
      await settle();
      expect(store.completions, 1);
    },
  );

  test(
    'distinct purchase tokens are processed even with the same order ID',
    () async {
      store.updates.add([
        event(PurchaseStatus.purchased, token: 'test-token-a'),
        event(PurchaseStatus.purchased, token: 'test-token-b'),
      ]);
      await settle();
      expect(store.completions, 2);
      expect(purchase.canBuy(SupportItem.coffee), isTrue);
    },
  );

  test(
    'one purchase token is completed once across order ID variants',
    () async {
      store.updates.add([
        event(PurchaseStatus.purchased, orderId: null, token: 'test-token-a'),
        event(
          PurchaseStatus.restored,
          orderId: 'later-order',
          token: 'test-token-a',
        ),
      ]);
      await settle();
      expect(store.completions, 1);
      expect(purchase.canBuy(SupportItem.coffee), isTrue);
    },
  );

  test('canceled and failed payments do not show thanks or complete', () async {
    for (final status in [PurchaseStatus.canceled, PurchaseStatus.error]) {
      await purchase.buy(SupportItem.coffee);
      store.updates.add([event(status)]);
      await settle();
      expect(purchase.busy, isFalse);
      expect(purchase.message, isNot(contains('감사')));
    }
    expect(store.completions, 0);
  });

  test(
    'unavailable, missing and offline product cannot be purchased',
    () async {
      store.available = false;
      await purchase.load();
      await purchase.buy(SupportItem.coffee);
      expect(purchase.canBuy(SupportItem.coffee), isFalse);
      store.available = true;
      store.missing = true;
      await purchase.load();
      expect(purchase.message, contains('준비 중'));
      store.failQuery = true;
      await purchase.load();
      expect(purchase.price(SupportItem.coffee), isNull);
      expect(store.buys, 0);
      store.failQuery = false;
      store.missing = false;
      await purchase.load();
      expect(purchase.canBuy(SupportItem.coffee), isTrue);
    },
  );

  test('missing or stale coffee price only disables coffee', () async {
    store.items = [store.soup];
    await purchase.load();
    expect(purchase.canBuy(SupportItem.coffee), isFalse);
    store.items.add(
      ProductDetails(
        id: SupportItem.coffee.id,
        title: '커피',
        description: '',
        price: '₩1,300',
        rawPrice: 1300,
        currencyCode: 'KRW',
      ),
    );
    await purchase.load();
    await purchase.buy(SupportItem.coffee);
    expect(store.buys, 0);
    await purchase.buy(SupportItem.gukbap);
    expect(store.bought, SupportItem.gukbap.id);
  });

  test('recovering coffee does not unlock a pending bowl', () async {
    store.recovered = [
      event(PurchaseStatus.pending, id: SupportItem.gukbap.id, token: 'soup'),
      event(PurchaseStatus.restored, token: 'coffee'),
    ];
    await purchase.load();
    expect(purchase.canBuy(SupportItem.coffee), isFalse);
    store.updates.add([
      event(PurchaseStatus.purchased, id: SupportItem.gukbap.id, token: 'soup'),
    ]);
    await settle();
    expect(store.completions, 2);
    expect(purchase.canBuy(SupportItem.gukbap), isTrue);
  });

  test('launch failure releases buy button', () async {
    store.opens = false;
    await purchase.buy(SupportItem.coffee);
    expect(purchase.busy, isFalse);
    expect(purchase.message, contains('결제 창'));
  });

  test(
    'unfinished completion blocks new payment until retry succeeds',
    () async {
      store.failComplete = true;
      store.updates.add([event(PurchaseStatus.purchased)]);
      await settle();
      await purchase.buy(SupportItem.coffee);
      expect(store.buys, 0);
      expect(purchase.message, isNot(contains('감사')));
      store.failComplete = false;
      await purchase.load();
      expect(store.completions, 1);
      expect(purchase.canBuy(SupportItem.coffee), isTrue);
    },
  );

  test(
    'recover unfinished purchase after restart and preserve pending state',
    () async {
      store.recovered = [event(PurchaseStatus.pending)];
      await purchase.load();
      expect(purchase.busy, isTrue);
      expect(store.completions, 0);
      store.recovered = [event(PurchaseStatus.purchased)];
      await purchase.load();
      expect(store.completions, 1);
      expect(purchase.busy, isFalse);
    },
  );

  test('unrelated products never update support or get completed', () async {
    store.updates.add([event(PurchaseStatus.purchased, id: 'other')]);
    await settle();
    expect(store.completions, 0);
    expect(purchase.message, isNull);
  });

  testWidgets('top right support opens page at narrow width and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = await StudyController.load(MemoryStorage(), bank);
    await controller.skipExamIntro();
    final appStore = FakeSupportStore();
    addTearDown(appStore.updates.close);
    await tester.pumpWidget(
      GongbuApp(controller: controller, supportStore: appStore),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('후원')).dx, greaterThan(260));
    await tester.tap(find.text('후원'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportPage), findsOneWidget);
    expect(find.textContaining('운영비에 소중히'), findsOneWidget);
    expect(find.text('₩1,500'), findsOneWidget);
    await tester.ensureVisible(find.text('국밥 한 그릇'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('국밥 한 그릇'));
    await tester.pump();
    expect(appStore.buys, 1);
    expect(appStore.bought, SupportItem.gukbap.id);
    expect(find.text('₩10,000'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    appStore.updates.add([
      event(PurchaseStatus.purchased, id: SupportItem.gukbap.id),
    ]);
    await tester.pumpAndSettle();
    // The page is gone, but app-scoped payment processing remains active.
    expect(appStore.completions, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('unregistered product shows honest disabled state', (
    tester,
  ) async {
    store.missing = true;
    final pagePurchase = SupportPurchase(store);
    addTearDown(pagePurchase.dispose);
    await tester.pumpWidget(
      MaterialApp(home: SupportPage(purchase: pagePurchase)),
    );
    await tester.pumpAndSettle();
    expect(find.text('준비 중'), findsNWidgets(2));
    for (final button in tester.widgetList<FilledButton>(
      find.byType(FilledButton),
    )) {
      expect(button.onPressed, isNull);
    }
    await tester.scrollUntilVisible(find.textContaining('현재는 결제할 수 없습니다'), 150);
    expect(store.buys, 0);
  });
}
