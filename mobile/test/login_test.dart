import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/login_screen.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'study_test.dart' show MemoryStorage;
import 'google_fake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform shows only its provider and guest without creating a fake session',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final provider = platform == TargetPlatform.android
            ? 'Google'
            : 'Apple';
        final hidden = platform == TargetPlatform.android ? 'Apple' : 'Google';
        final storage = MemoryStorage()..guestEntryAccepted = false;
        final c = await StudyController.load(storage, bank);
        await c.skipExamIntro();
        final original = c.export();
        await tester.pumpWidget(
          GongbuApp(
            controller: c,
            googleGateway: FakeGoogleGateway(available: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('$hidden로 계속하기'), findsNothing);
        expect(
          find.byKey(ValueKey('${hidden.toLowerCase()}-sign-in')),
          findsNothing,
        );
        {
          await tester.ensureVisible(find.text('$provider로 계속하기'));
          await tester.tap(find.text('$provider로 계속하기'));
          await tester.pumpAndSettle();
          expect(find.text('$provider 로그인 연결 준비 중'), findsOneWidget);
          expect(c.guestEntryAccepted, false);
          expect(c.export(), original);
          await tester.tap(find.text('확인'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('게스트로 시작하기'));
        await tester.tap(find.text('게스트로 시작하기'));
        await tester.pumpAndSettle();
        expect(find.byType(Home), findsOneWidget);
        expect(c.guestEntryAccepted, true);
        final reopened = await StudyController.load(storage, bank);
        await tester.pumpWidget(
          GongbuApp(key: const ValueKey('reopened'), controller: reopened),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(Home), findsOneWidget);
      },
    );
  }

  testWidgets('old learning data survives the first guest selection', (
    tester,
  ) async {
    final storage = MemoryStorage()..guestEntryAccepted = false;
    final c = await StudyController.load(storage, bank);
    await c.skipExamIntro();
    await c.star(bank.questions.first.id);
    await c.start([bank.questions.first]);
    final before = c.export();
    final identity = c.guestId;
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('이 기기의 기존 학습 기록을 그대로 이어갑니다.'), findsOneWidget);
    await tester.ensureVisible(find.text('게스트로 시작하기'));
    await tester.tap(find.text('게스트로 시작하기'));
    await tester.pumpAndSettle();
    expect(c.export(), before);
    expect(c.guestId, identity);
    expect(c.canResume, true);
  });

  testWidgets(
    'metadata write failure stays on selection and preserves records',
    (tester) async {
      final storage = MemoryStorage()..guestEntryAccepted = false;
      final c = await StudyController.load(storage, bank);
      await c.skipExamIntro();
      storage.fail = true;
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('게스트로 시작하기'));
      await tester.tap(find.text('게스트로 시작하기'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.textContaining('시작 설정을 저장하지 못했습니다.'), findsOneWidget);
      expect(c.guestEntryAccepted, false);
      expect(c.busy, false);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform short phone with larger text can reach every action without overflow',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = await StudyController.load(
          MemoryStorage()..guestEntryAccepted = false,
          bank,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.6),
              ),
              child: LoginScreen(controller: c, onGuest: c.continueAsGuest),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final text in [
          platform == TargetPlatform.android ? 'Google로 계속하기' : 'Apple로 계속하기',
          '게스트로 시작하기',
        ]) {
          await tester.ensureVisible(find.text(text));
          await tester.pumpAndSettle();
          expect(find.text(text).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  testWidgets(
    'my page reopens provider selection and guest returns without replacing the home',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.skipExamIntro();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('마이페이지'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('로그인 방법 보기'),
        350,
        scrollable: find
            .descendant(
              of: find.byType(IndexedStack),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('로그인 방법 보기')),
        alignment: 0.35,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('로그인 방법 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Google로 계속하기'), findsOneWidget);
      expect(find.text('Apple로 계속하기'), findsNothing);
      await tester.ensureVisible(find.text('게스트로 시작하기'));
      await tester.tap(find.text('게스트로 시작하기'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'SQLite remembers only local guest entry; backups do not change it',
    () async {
      sqfliteFfiInit();
      final storage = await SqliteStudyStorage.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final c = await StudyController.load(storage, bank);
      expect(c.guestEntryAccepted, false);
      await c.continueAsGuest();
      await c.restore(c.export());
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.guestEntryAccepted, true);
      expect(reopened.export(), isNot(contains('guest_entry_accepted')));
      await storage.database.close();
    },
  );
}
