import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());
  const portrait = Size(800, 1280), landscape = Size(1280, 800);

  Future<void> resize(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  Future<void> rail(WidgetTester t, String title) async {
    final target = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text(title),
    );
    await t.ensureVisible(target);
    await t.tap(target);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets(
    'Tablet rail, adaptive catalog, shelf details and review preview survive rotation',
    (t) async {
      addTearDown(t.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      final papers = bank.papers
          .where((p) => p.first.key.isNotEmpty)
          .take(2)
          .toList();
      for (final p in papers) {
        await c.savePaper(p, true);
      }
      final q = papers.first.first;
      await c.star(q.id);
      await resize(t, portrait);
      await t.pumpWidget(MaterialApp(home: Home(controller: c)));
      await t.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      await rail(t, '기출문제');
      int columns() =>
          (t.widget<SliverGrid>(find.byType(SliverGrid).first).gridDelegate
                  as SliverGridDelegateWithFixedCrossAxisCount)
              .crossAxisCount;
      expect(columns(), 6);
      await resize(t, landscape);
      expect(columns(), 10);
      await rail(t, '내 책장');
      expect(find.text('시험지 상세'), findsOneWidget);
      await resize(t, portrait);
      expect(find.text('시험지 상세'), findsNothing);
      await resize(t, landscape);
      await rail(t, '복습');
      await t.tap(find.textContaining('즐겨찾기 1').first);
      await t.pumpAndSettle();
      expect(find.text('문제 미리보기'), findsOneWidget);
      expect(c.session, isNull);
      await rail(t, '마이페이지');
      expect(find.text('과목별 분석'), findsOneWidget);
      expect(find.text('학습 요약'), findsOneWidget);
      await resize(t, const Size(915, 412));
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    },
  );
  for (final id in [
    'official-2024-national-mechanics-01',
    'realtor-29-stage1-A-07',
    'realtor-37-stage1-33',
  ]) {
    testWidgets(
      'Reader keeps the selected answer across tablet rotation: $id',
      (t) async {
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final c = await StudyController.load(MemoryStorage(), bank);
        final q = bank.byId[id]!;
        await c.start([q]);
        await resize(t, landscape);
        await t.pumpWidget(MaterialApp(home: Reader(controller: c)));
        await t.pumpAndSettle();
        final option = find.byKey(const ValueKey('practice-option-0'));
        expect(t.getCenter(option).dx, greaterThan(640));
        expect(t.getCenter(find.byType(PaperHtml).first).dx, lessThan(640));
        await t.tap(option);
        await t.pumpAndSettle();
        await resize(t, portrait);
        expect(find.text('답안 선택'), findsNothing);
        await resize(t, landscape);
        final button = find.widgetWithText(FilledButton, '채점하기');
        final list = t
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byType(ListView).last,
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        while (button.evaluate().isEmpty && list.extentAfter > 1) {
          list.jumpTo(list.maxScrollExtent);
          await t.pumpAndSettle();
        }
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
        expect(c.attempts.single['answer'], 0);
        t.platformDispatcher.textScaleFactorTestValue = 1.5;
        await resize(t, landscape);
        await resize(t, portrait);
        expect(c.attempts, hasLength(1));
      },
    );
  }

  testWidgets(
    'Timed exam hides both panes on pause and retains the answer on rotation',
    (t) async {
      addTearDown(t.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      final exam = buildTimedExams(bank)
          .firstWhere((p) => p.profile == 'realtor-stage1' && p.available);
      await c.startMock(exam);
      await resize(t, landscape);
      await t.pumpWidget(MaterialApp(home: TimedExamScreen(controller: c)));
      await t.pumpAndSettle();
      final option = find.byKey(const ValueKey('mock-option-0'));
      expect(t.getCenter(option).dx, greaterThan(640));
      expect(t.getCenter(find.byType(PaperHtml).first).dx, lessThan(640));
      await t.tap(option);
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.pause));
      await t.pumpAndSettle();
      expect(find.byType(PaperHtml), findsNothing);
      expect(option, findsNothing);
      await resize(t, portrait);
      await t.tap(find.text('모의고사 재개'));
      await t.pumpAndSettle();
      await resize(t, landscape);
      expect(c.activeMock!['answers'][exam.questions.first.id], 0);
      expect(c.attempts, isEmpty);
      expect(find.text('스마트 기출 자체 해설'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Small tablet with large type can navigate, without clipping the rail',
    (t) async {
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.savePaper(bank.papers.first, true);
      await resize(t, const Size(600, 900));
      await t.pumpWidget(MaterialApp(home: Home(controller: c)));
      await t.pumpAndSettle();
      for (final label in ['기출문제', '내 책장', '복습', '마이페이지', '홈']) {
        await rail(t, label);
      }
      await resize(t, const Size(960, 600));
      expect(find.byType(NavigationRail), findsOneWidget);
      await rail(t, '내 책장');
      expect(find.text('시험지 상세'), findsNothing);
    },
  );
}
