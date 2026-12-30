import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/app_update.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'app_update_test.dart' show FakeAppUpdates;
import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });

  testWidgets(
    'startup notice opens download site and dismisses without changing study data',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.skipExamIntro();
      final before = c.export();
      final opened = <Uri>[];
      final updates = AppUpdateController(
        gateway: FakeAppUpdates(),
        openUrl: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      addTearDown(updates.dispose);
      await tester.pumpWidget(
        GongbuApp(controller: c, updateController: updates),
      );
      await tester.pumpAndSettle();
      expect(find.text('새 버전 0.3.4+7이 나왔어요.'), findsOneWidget);
      final download = find.descendant(
        of: find.byType(AppUpdateNotice),
        matching: find.text('다운로드 사이트'),
      );
      await tester.tap(download.hitTestable().last);
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse(appDownloadPage)]);
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      expect(find.text('새 버전 0.3.4+7이 나왔어요.'), findsNothing);
      expect(c.export(), before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'update arrival and lifecycle recheck keep active reader and answer mounted',
    (tester) async {
      final gateway = FakeAppUpdates()..pending = Completer<AppRelease>();
      var now = DateTime.utc(2026, 12, 30);
      final updates = AppUpdateController(gateway: gateway, now: () => now);
      addTearDown(updates.dispose);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.skipExamIntro();
      final q = bank.byId['official-2024-national-mechanics-01']!;
      await c.start([q]);
      await c.star(q.id);
      await c.answer(q, q.key.first, 'sure');
      await tester.pumpWidget(
        GongbuApp(controller: c, updateController: updates),
      );
      await tester.pumpAndSettle();
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => Reader(controller: c)));
      await tester.pumpAndSettle();
      final readerElement = tester.element(find.byType(Reader));
      final before = c.export();
      gateway.pending!.complete(gateway.release);
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(Reader)), same(readerElement));
      expect(find.text('새 버전 0.3.4+7이 나왔어요.'), findsOneWidget);
      expect(c.export(), before);
      expect(c.session!['answers'][q.id]['correct'], isTrue);
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(Reader)), same(readerElement));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(gateway.requests, 1);
      now = now.add(const Duration(hours: 6));
      gateway.pending = null;
      gateway.release = const AppRelease('0.3.5', 8);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(gateway.requests, 2);
      expect(find.text('새 버전 0.3.5+8이 나왔어요.'), findsOneWidget);
      expect(tester.element(find.byType(Reader)), same(readerElement));
      expect(c.export(), before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settings show actual installed version and manual offline recovery',
    (tester) async {
      final gateway = FakeAppUpdates()..failure = StateError('offline');
      final updates = AppUpdateController(gateway: gateway);
      addTearDown(updates.dispose);
      await updates.check();
      await tester.pumpWidget(
        AppUpdateScope(
          controller: updates,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: AppUpdateSettings()),
            ),
          ),
        ),
      );
      expect(find.text('설치 버전 0.3.3+6'), findsOneWidget);
      expect(find.textContaining('인터넷 연결 후'), findsOneWidget);
      gateway.failure = null;
      await tester.tap(find.text('새 버전 확인'));
      await tester.pumpAndSettle();
      expect(find.text('새 버전 0.3.4+7을 받을 수 있어요.'), findsOneWidget);
      expect(gateway.requests, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Play installation uses store action and retains download site link',
    (tester) async {
      final gateway = FakeAppUpdates()
        ..current = const InstalledApp(
          '0.3.3',
          6,
          installerStore: 'com.android.vending',
        );
      final opened = <Uri>[];
      final updates = AppUpdateController(
        gateway: gateway,
        openUrl: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      addTearDown(updates.dispose);
      await updates.check();
      await tester.pumpWidget(
        AppUpdateScope(
          controller: updates,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: AppUpdateSettings()),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Play 스토어 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('다운로드 사이트'));
      await tester.pumpAndSettle();
      expect(opened, [appPlayStoreUrl, Uri.parse(appDownloadPage)]);
      expect(find.text('새 버전 확인'), findsNothing);
      expect(gateway.requests, 0);
    },
  );
}
