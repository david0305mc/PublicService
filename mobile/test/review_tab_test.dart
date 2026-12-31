import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late List<Question> qs;
  late StudyController c;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
    qs = [
      for (final subject in ['mechanics', 'korean'])
        ...bank.papers
            .firstWhere((p) => p.source == 'national' && p.subject == subject)
            .questions
            .take(6),
    ];
  });
  Future<void> answer(
    int index,
    int daysAgo, {
    bool right = false,
    String confidence = 'sure',
  }) async {
    final q = qs[index];
    await c.start([q]);
    final now = DateTime.now();
    await c.answer(
      q,
      right ? q.key.first : [0, 1, 2, 3].firstWhere((i) => !q.key.contains(i)),
      confidence,
      now: DateTime(now.year, now.month, now.day - daysAgo, 9),
    );
    await c.next();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NavigationDestination).at(3));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'review filters distinguish uncertain correct answers, due dates and wrong answers',
    (tester) async {
      c = await StudyController.load(MemoryStorage(), bank);
      await answer(0, 2);
      await answer(6, 1, right: true, confidence: 'unsure');
      await answer(7, 0, right: true, confidence: 'unknown');
      await answer(8, 0, right: true);
      await c.star(qs[0].id);
      final before = c.export();
      await open(tester);
      expect(find.text('밀린 복습 1 · 오늘 예정 1'), findsOneWidget);
      expect(find.text('오답 1'), findsOneWidget);
      expect(find.text('즐겨찾기 1'), findsOneWidget);
      await tap(tester, find.text('국어 1'));
      expect(find.text(qs[6].preview), findsOneWidget);
      expect(find.text(qs[0].preview), findsNothing);
      await tap(tester, find.text('헷갈림 2'));
      expect(find.text(qs[7].preview), findsOneWidget);
      await tap(tester, find.byTooltip('복습 검색'));
      await tester.enterText(find.byType(TextField), '없는과목zzz');
      await tester.pumpAndSettle();
      await tap(tester, find.text('필터 초기화'));
      await tap(tester, find.text('오늘 복습 2'));
      await tap(tester, find.text('내일'));
      expect(find.text('2문제 미리 복습 시작'), findsOneWidget);
      expect(c.export(), before);
      await tap(tester, find.text('2문제 미리 복습 시작'));
      expect(c.sessionQuestions, unorderedEquals([qs[7], qs[8]]));
    },
  );
  testWidgets('the selected review order and all option apply to the session', (
    tester,
  ) async {
    c = await StudyController.load(MemoryStorage(), bank);
    for (var i = 0; i < qs.length; i++) {
      await answer(i, 2);
    }
    await answer(11, 1);
    await open(tester);
    expect(find.text('10문제 복습 시작'), findsOneWidget);
    await tap(tester, find.text('전체'));
    await tap(tester, find.text('예정일순'));
    await tap(tester, find.text('자주 틀린순').last);
    expect(find.text('오답 2회'), findsOneWidget);
    await tap(tester, find.text('12문제 복습 시작'));
    expect(c.sessionQuestions, hasLength(12));
    expect(c.sessionQuestions.first, qs[11]);
  });
  testWidgets(
    'shuffle keeps the visible order when starting a five-question set',
    (tester) async {
      c = await StudyController.load(MemoryStorage(), bank);
      for (var i = 0; i < 6; i++) {
        await answer(i, i + 1);
      }
      await open(tester);
      await tap(tester, find.text('5문제'));
      await tap(tester, find.text('예정일순'));
      await tap(tester, find.text('무작위').last);
      await tap(tester, find.byTooltip('다시 섞기'));
      final visible =
          qs
              .take(6)
              .where((q) => find.text(q.label).evaluate().isNotEmpty)
              .toList()
            ..sort(
              (a, b) => tester
                  .getTopLeft(find.text(a.label))
                  .dy
                  .compareTo(tester.getTopLeft(find.text(b.label)).dy),
            );
      expect(visible.length, greaterThanOrEqualTo(5));
      await tap(tester, find.text('5문제 복습 시작'));
      expect(c.sessionQuestions, visible.take(5).toList());
    },
  );
  testWidgets(
    'first use and a cleared queue offer actions without a disabled batch',
    (tester) async {
      c = await StudyController.load(MemoryStorage(), bank);
      await open(tester);
      expect(find.text('첫 문제 풀어보기'), findsOneWidget);
      expect(find.text('10문제'), findsNothing);
      await answer(0, 0);
      await tester.pumpAndSettle();
      expect(find.text('내일 복습 예정 1문제'), findsOneWidget);
      await tap(tester, find.text('오답 풀기'));
      expect(find.text('오답 1회'), findsOneWidget);
    },
  );
}
