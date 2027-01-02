import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/apple_account.dart';
import 'package:gongbu_mobile/google_account.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:gongbu_mobile/sync_service.dart';
import 'package:gongbu_mobile/sync_api.dart';

import 'study_test.dart' show MemoryStorage;
import 'sync_fake.dart';

class _AppleServer extends FakeSyncServer {
  @override
  Future<SyncSession> openSession(String idToken) {
    expect(idToken.split('.'), hasLength(3));
    return super.openSession('opaque');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.david.smartstudy/apple');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var mode = 'success';
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.load());
  setUp(() {
    mode = 'success';
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'authorized') return mode != 'revoked';
      expect(call.method, 'signIn');
      if (mode == 'cancel') throw PlatformException(code: 'canceled');
      final body = base64Url.encode(
        utf8.encode(
          jsonEncode({
            'sub': 'opaque',
            'nonce': mode == 'wrong' ? 'wrong' : call.arguments,
          }),
        ),
      );
      return {'user': 'opaque', 'token': 'a.$body.b'};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('reject an unexpected nonce', () async {
    mode = 'wrong';
    await expectLater(NativeAppleGateway().signIn(), throwsFormatException);
  });
  testWidgets(
    'Apple login requires the server, keeps the guest separate and restores only an authorized session',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final c = await StudyController.load(
        MemoryStorage()..guestEntryAccepted = false,
        bank,
      );
      final api = _AppleServer();
      final keys = MemorySessions();
      final store = AppleSessionStore(keys);
      final sync = SyncService(api: api, sessions: store);
      await tester.pumpWidget(GongbuApp(controller: c, sync: sync));
      await tester.pumpAndSettle();
      Future<void> press() async {
        final button = find.text('Apple로 계속하기');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      mode = 'cancel';
      await press();
      expect(find.text('Apple 로그인을 취소했습니다.'), findsOneWidget);
      expect(c.account, isNull);
      mode = 'success';
      api.failure = SyncProblem.login;
      await press();
      expect(sync.connected, isFalse);
      expect(keys.tokens, isEmpty);
      api.failure = null;
      await press();
      expect(sync.connected, isTrue);
      final account = c.account!;
      expect(keys.tokens[account], isNot(contains('a.')));
      expect(await store.read(account), isNotNull);
      final scope = tester.element(find.byType(Scaffold).first);
      final session = GoogleAccountScope.maybeOf(scope)!;
      expect(session.profile!.idToken, isNull);
      mode = 'revoked';
      await messenger.handlePlatformMessage(
        'app.david.smartstudy/apple',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('credentialChanged'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(session.signedIn, isFalse);
      expect(sync.active, isFalse);
      expect(find.text('Apple로 계속하기'), findsOneWidget);
      expect(sync.connected, isFalse);
      expect(await store.read(account), isNull);
      expect(keys.tokens, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
