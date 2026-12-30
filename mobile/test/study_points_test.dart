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
    expect(find.text('학습 포인트 1P · 오늘 +1P'), findsOneWidget);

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
    expect(find.text('학습 포인트 1P · 오늘 +1P'), findsOneWidget);
    await expectReader('이 문제의 오늘 포인트는 이미 받았어요');
  });
}
