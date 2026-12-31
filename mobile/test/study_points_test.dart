import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late StudyPaper paper;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
    paper = bank.papers.firstWhere(
      (p) => p.subject == 'mechanics' && p.source == 'local',
    );
  });

  Future<void> solve(StudyController c, bool right, DateTime now) async {
    await c.openPaper(paper, restart: true);
    final q = paper.first;
    final wrong = [0, 1, 2, 3].firstWhere((i) => !q.key.contains(i));
    await c.answer(q, right ? q.key.first : wrong, 'unknown', now: now);
  }

  test(
    'a question earns one point a day and wrong answers cost none',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final day = DateTime(2026, 12, 30, 9);
      expect(c.points, 0);

      await solve(c, false, day);
      expect(c.points, 0);
      expect(c.earnedPoint(c.attempts.last as Map), isFalse);

      await solve(c, true, day.add(const Duration(minutes: 1)));
      expect(c.points, 1);
      expect(c.earnedPoint(c.attempts.last as Map), isTrue);

      await solve(c, true, day.add(const Duration(minutes: 2)));
      expect(c.points, 1);
      expect(c.earnedPoint(c.attempts.last as Map), isFalse);

      await solve(c, false, day.add(const Duration(minutes: 3)));
      expect(c.points, 1);

      await solve(c, true, day.add(const Duration(days: 1)));
      expect(c.points, 2);
      expect(c.earnedPoint(c.attempts.last as Map), isTrue);
      expect(c.pointsOn('2026-12-30'), 1);
      expect(c.pointsOn('2026-12-31'), 1);
    },
  );

  test(
    'restarting the app and merging a backup keep the same points',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await solve(c, true, DateTime(2026, 12, 29));
      await solve(c, true, DateTime(2026, 12, 30));
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.points, 2);
      reopened.state = mergeStudyRecords(reopened.state, c.state);
      expect(reopened.points, 2);
    },
  );

  test(
    'weekly points start again on Monday and the total keeps growing',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final sunday = DateTime(2027, 1, 3, 23, 59);
      final monday = DateTime(2027, 1, 4);
      await solve(
        c,
        true,
        DateTime(2026, 12, 27, 12),
      ); // Sunday, a week earlier
      await solve(c, true, DateTime(2026, 12, 28)); // Monday
      await solve(c, true, DateTime(2026, 12, 28, 1)); // Same day, no point
      await solve(c, false, DateTime(2026, 12, 29));
      await solve(c, true, sunday);
      expect(c.pointsInWeek(sunday), 2);
      expect(c.pointsLastWeek(sunday), 1);
      expect(c.pointsInWeek(monday), 0);
      expect(c.pointsLastWeek(monday), 2);
      await solve(c, true, monday);
      expect(c.pointsInWeek(monday), 1);
      expect(c.pointsInWeek(sunday), 2);
      expect(c.points, 4);
    },
  );

  testWidgets(
    'home goal, calendar streak, record details and account shortcut',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      final now = DateTime.now();
      await solve(c, true, DateTime(now.year, now.month, now.day - 4));
      await solve(c, false, DateTime(now.year, now.month, now.day - 2));
      await solve(c, true, DateTime(now.year, now.month, now.day - 1));
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      expect(find.text('2일'), findsOneWidget);
      expect(find.text('후원하기'), findsOneWidget);
      await solve(c, false, now);
      await tester.pumpAndSettle();
      expect(find.text('3일'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('10%'), findsOneWidget);
      await tester.tap(find.byTooltip('하루 목표 설정'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '5문항'));
      await tester.pumpAndSettle();
      expect(find.text('20%'), findsOneWidget);
      expect(
        (await StudyController.load(
          storage,
          bank,
        )).state['settings']['dailyGoal'],
        5,
      );
      expect(c.marks.containsKey('setting:dailyGoal'), isTrue);
      await tester.tap(find.text('연속 학습'));
      await tester.pumpAndSettle();
      expect(find.text('학습 기록'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('게스트 · 기기 저장'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('home and grading show points on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await StudyController.load(MemoryStorage(), bank);
    await solve(c, true, DateTime.now());
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    expect(find.text('1P'), findsOneWidget);
    expect(find.text('1일'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    Future<void> expectReader(String text) async {
      await tester.ensureVisible(find.text('이어 풀기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('이어 풀기'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(text),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(text), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await expectReader('학습 포인트 +1P');
    await tester.pumpWidget(const SizedBox());
    await solve(c, true, DateTime.now());
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    expect(find.text('1P'), findsOneWidget);
    expect(find.text('1일'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    await expectReader('이 문제의 오늘 포인트는 이미 받았어요');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('마이페이지'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('자세히'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('자세히'));
    await tester.pumpAndSettle();
    expect(find.text('포인트 이번 주 1P · 누적 1P'), findsOneWidget);
    expect(find.text('오늘 +1P · 지난주 0P'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
