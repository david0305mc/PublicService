import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/google_account.dart';
import 'package:gongbu_mobile/login_screen.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:gongbu_mobile/sync_api.dart';
import 'package:gongbu_mobile/sync_service.dart';

import 'google_fake.dart';
import 'study_test.dart' show MemoryStorage;
import 'sync_fake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.load());

  Future<(StudyController, FakeSyncServer, FakeGoogleGateway)> open(
    WidgetTester tester, {
    bool record = true,
  }) async {
    final c = await StudyController.load(
      MemoryStorage()..guestEntryAccepted = false,
      bank,
    );
    if (record) await c.star(bank.questions.first.id);
    final server = FakeSyncServer();
    final gateway = FakeGoogleGateway()
      ..next = const GoogleProfile(
        id: 'kim',
        email: 'learner@example.com',
        idToken: 'kim',
      );
    await tester.pumpWidget(
      GongbuApp(
        controller: c,
        googleGateway: gateway,
        sync: SyncService(api: server, sessions: MemorySessions()),
      ),
    );
    await tester.pumpAndSettle();
    return (c, server, gateway);
  }

  // An account without an exam is asked for one before the home page opens.
  Future<void> skipPicker(WidgetTester tester) async {
    final later = find.text('나중에 고르기');
    if (find.byType(AlertDialog).evaluate().isNotEmpty) return;
    if (find.byType(ExamPicker).evaluate().isEmpty) return;
    await tester.scrollUntilVisible(
      later,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(later);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
    await skipPicker(tester);
  }

  Future<void> myPage(WidgetTester tester, String target) async {
    await tester.tap(find.text('마이페이지').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(target),
      200,
      scrollable: find
          .descendant(
            of: find.byType(IndexedStack),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'signing in asks about guest records, joins them and shows the sync state',
    (tester) async {
      final (c, server, _) = await open(tester);
      expect(find.textContaining('다른 기기에서도 이어집니다'), findsOneWidget);
      await press(tester, 'Google로 계속하기');
      expect(find.text('이 기기의 기록을 계정에 합칠까요?'), findsOneWidget);
      await press(tester, '합치기');
      expect(find.text('계정 · 동기화'), findsOneWidget);
      expect(c.bookmarks, hasLength(1));
      expect(server.accounts.values.single.rows, hasLength(1));
      await myPage(tester, '지금 동기화');
      expect(find.textContaining('마지막 동기화: 오늘'), findsOneWidget);
      expect(find.text('로그인 전 기록 합치기'), findsNothing);
      expect(find.text('로그인 방법 보기', skipOffstage: false), findsNothing);
      await c.star(bank.questions[1].id);
      await tester.pumpAndSettle();
      expect(find.text('아직 올리지 않은 변경 1개'), findsOneWidget);
      server.failure = SyncProblem.network;
      await press(tester, '지금 동기화');
      expect(find.textContaining('인터넷에 연결되면'), findsOneWidget);
      server.failure = null;
      await press(tester, '지금 동기화');
      expect(find.textContaining('아직 올리지 않은'), findsNothing);
      expect(server.accounts.values.single.rows, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('declined guest records stay separate and can be joined later', (
    tester,
  ) async {
    final (c, server, _) = await open(tester);
    await press(tester, 'Google로 계속하기');
    await press(tester, '합치지 않기');
    expect(c.bookmarks, isEmpty);
    expect(server.accounts.values.single.rows, isEmpty);
    await myPage(tester, '로그인 전 기록 합치기');
    await press(tester, '로그인 전 기록 합치기');
    await press(tester, '합치기');
    expect(c.bookmarks, hasLength(1));
    expect(server.accounts.values.single.rows, hasLength(1));
  });

  testWidgets('a server that cannot be reached undoes the Google login', (
    tester,
  ) async {
    final (c, server, gateway) = await open(tester);
    server.failure = SyncProblem.server;
    await press(tester, 'Google로 계속하기');
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.textContaining('서버에 연결하지 못했어요'), findsOneWidget);
    expect(gateway.signOuts, 1);
    expect(c.account, isNull);
    expect(c.bookmarks, hasLength(1));
    await press(tester, '게스트로 시작하기');
    expect(find.text('게스트 · 기기 저장'), findsOneWidget);
  });

  testWidgets('an ended session keeps study open and is renewed from my page', (
    tester,
  ) async {
    final (c, server, gateway) = await open(tester, record: false);
    await press(tester, 'Google로 계속하기');
    expect(find.text('이 기기의 기록을 계정에 합칠까요?'), findsNothing);
    await c.star(bank.questions.first.id);
    server.sessions.clear();
    await myPage(tester, '지금 동기화');
    await press(tester, '지금 동기화');
    expect(find.byType(Home), findsOneWidget);
    expect(find.textContaining('로그인이 만료됐어요'), findsOneWidget);
    await press(tester, '다시 로그인');
    expect(gateway.signIns, 2);
    expect(server.accounts.values.single.rows, hasLength(1));
    expect(find.text('지금 동기화'), findsOneWidget);
  });

  testWidgets('someone signed in before sync existed can start it', (
    tester,
  ) async {
    final c = await StudyController.load(
      MemoryStorage()
        ..guestEntryAccepted = false
        ..googleEntryPreferred = true,
      bank,
    );
    await c.star(bank.questions.first.id);
    final server = FakeSyncServer();
    const profile = GoogleProfile(
      id: 'kim',
      email: 'learner@example.com',
      idToken: 'kim',
    );
    final gateway = FakeGoogleGateway()
      ..next = profile
      ..previous = profile;
    await tester.pumpWidget(
      GongbuApp(
        controller: c,
        googleGateway: gateway,
        sync: SyncService(api: server, sessions: MemorySessions()),
      ),
    );
    await tester.pumpAndSettle();
    await skipPicker(tester);
    expect(find.text('Google · 기기 저장'), findsOneWidget);
    expect(server.sessions, isEmpty, reason: 'nothing leaves without a tap');
    await myPage(tester, '동기화 시작');
    await press(tester, '동기화 시작');
    await press(tester, '합치기');
    expect(server.accounts.values.single.rows, hasLength(1));
    expect(find.text('계정 · 동기화'), findsOneWidget);
  });

  testWidgets('a restart opens the account without asking to sign in', (
    tester,
  ) async {
    final storage = MemoryStorage()..guestEntryAccepted = false;
    final id = FakeSyncServer.idOf('kim');
    final server = FakeSyncServer();
    final keys = MemorySessions();
    final session = await server.openSession('kim');
    await keys.write(id, session.token);
    final before = await StudyController.load(storage, bank);
    await before.openAccount(id);
    final c = await StudyController.load(storage, bank);
    await tester.pumpWidget(
      GongbuApp(
        controller: c,
        googleGateway: FakeGoogleGateway(),
        sync: SyncService(api: server, sessions: keys),
      ),
    );
    await tester.pumpAndSettle();
    await skipPicker(tester);
    expect(find.text('계정 · 동기화'), findsOneWidget);
    expect(server.requests, hasLength(1));
  });

  testWidgets('a second phone waits for the exam of the account', (
    tester,
  ) async {
    final first = await StudyController.load(MemoryStorage(), bank);
    final server = FakeSyncServer();
    final sync = SyncService(api: server, sessions: MemorySessions());
    await sync.attach(first);
    await sync.connect('kim');
    await first.configureExam(bank.tracks.first['id'] as String, ['national']);
    expect(await sync.sync(), isTrue);
    sync.dispose();

    final c = await StudyController.load(
      MemoryStorage()..guestEntryAccepted = false,
      bank,
    );
    await tester.pumpWidget(
      GongbuApp(
        controller: c,
        googleGateway: FakeGoogleGateway()
          ..next = const GoogleProfile(
            id: 'kim',
            email: 'learner@example.com',
            idToken: 'kim',
          ),
        sync: SyncService(api: server, sessions: MemorySessions()),
      ),
    );
    await tester.pumpAndSettle();
    final gate = Completer<void>();
    server.onSync = () => gate.future;
    await tester.ensureVisible(find.text('Google로 계속하기'));
    await tester.tap(find.text('Google로 계속하기'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(server.requests.length, greaterThan(2));
    expect(find.byType(ExamPicker), findsNothing);
    expect(find.byType(Home), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(Home), findsOneWidget);
    expect(c.examConfigured, isTrue);
  });

  testWidgets('signing out keeps the records with a clear owner', (
    tester,
  ) async {
    final (c, server, _) = await open(tester, record: false);
    await press(tester, 'Google로 계속하기');
    await c.star(bank.questions.first.id);
    await myPage(tester, 'Google 로그아웃');
    await press(tester, 'Google 로그아웃');
    await press(tester, '계속');
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(server.sessions, isEmpty);
    expect(server.accounts.values.single.rows, hasLength(1));
    await press(tester, '게스트로 시작하기');
    expect(find.text('로그아웃 · 기기 저장'), findsOneWidget);
    expect(c.bookmarks, hasLength(1));
    await myPage(tester, '로그아웃한 계정의 기록이에요');
    expect(find.text('게스트로 학습 중'), findsNothing);
  });

  for (final keep in [true, false]) {
    testWidgets('account deletion, keeping records on this phone: $keep', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (c, server, gateway) = await open(tester, record: false);
      await press(tester, 'Google로 계속하기');
      await c.star(bank.questions.first.id);
      await myPage(tester, '계정과 서버 기록 삭제');
      await press(tester, '계정과 서버 기록 삭제');
      await press(tester, '취소');
      expect(server.accounts, hasLength(1));
      await press(tester, '계정과 서버 기록 삭제');
      await press(tester, keep ? '이 기기 기록은 남기기' : '이 기기 기록도 삭제');
      expect(server.accounts, isEmpty);
      expect(gateway.revoked, isTrue);
      expect(c.account, isNull);
      expect(c.bookmarks, hasLength(keep ? 1 : 0));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scores from another phone are listed without an answer page', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.change((s) {
      s['mobileMockSummaries']['m1'] = {
        'title': '다른 기기 시험',
        'profile': 'hann-advanced',
        'paperId': 'p',
        'finishedAt': DateTime(2026, 12, 29).millisecondsSinceEpoch,
        'score': 81.5,
        'thresholdMet': true,
        'expired': false,
        'usedMs': 1000,
        'subjects': <String, dynamic>{},
      };
    });
    await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('다른 기기 시험'), 300);
    expect(find.text('81.5점 · 2026-12-29'), findsOneWidget);
  });
}
