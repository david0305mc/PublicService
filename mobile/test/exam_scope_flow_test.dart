import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());

  Future<void> open(
    WidgetTester tester,
    StudyController c, {
    double scale = 1.5,
    double height = 800,
  }) async {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, int index) async {
    await tester.tap(find.byType(NavigationDestination).at(index));
    await tester.pumpAndSettle();
  }

  StudyPaper paper(String subject, String source) =>
      bank.papers.firstWhere((p) => p.subject == subject && p.source == source);
  String total(Iterable<StudyPaper> papers) =>
      '총 ${papers.length}권 · ${papers.fold<int>(0, (n, p) => n + p.questions.length)}문항';
  bool chosen(WidgetTester tester, String label) => tester
      .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
      .selected;

  List<String?> tabLabels(WidgetTester tester) =>
      tester.widgetList<Tab>(find.byType(Tab)).map((t) => t.text).toList();
  Future<void> chooseScope(WidgetTester tester, String label) async {
    await tap(tester, find.byIcon(Icons.arrow_drop_down));
    await tap(tester, find.widgetWithText(MenuItemButton, label));
  }

  /// Studied for two exams: one civil and one realtor paper.
  Future<StudyController> twoExams() async {
    final c = await StudyController.load(MemoryStorage(), bank);
    for (final p in [
      paper('mechanics', 'local'),
      bank.papers.firstWhere((p) => p.source == 'realtor-stage1'),
    ]) {
      await c.openPaper(p);
      final wrong = [0, 1, 2, 3].firstWhere((i) => !p.first.key.contains(i));
      await c.answer(p.first, wrong, 'sure', now: DateTime(2020));
      await c.star(p.first.id);
    }
    return c;
  }

  testWidgets('library narrows to my exam and widens on request', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('civil-9', ['local']);
    await open(tester, c);
    await tab(tester, 1);
    expect(find.text('내 시험 · 9급 일반토목'), findsOneWidget);
    expect(find.text(total(c.myPapers)), findsOneWidget);
    expect(tabLabels(tester), ['전체', '국어', '영어', '한국사', '응용역학개론', '토목설계']);
    // One source leaves nothing to choose.
    expect(find.text('전체 시행처'), findsNothing);
    await chooseScope(tester, '공무원 전체');
    final civil = bank.papers.where((p) => p.program == 'civil-service');
    expect(find.text(total(civil)), findsOneWidget);
    expect(tabLabels(tester), ['전체', '9급', '8급', '7급', '5급']);
    await chooseScope(tester, '모든 시험');
    expect(find.text(total(bank.papers)), findsOneWidget);
    expect(tabLabels(tester), ['전체', ...examKinds]);
    await tap(tester, find.widgetWithText(Tab, '8급'));
    expect(
      find.text(total(bank.papers.where((p) => p.examKind == '8급'))),
      findsOneWidget,
    );

    // A search ignores the open tab and the order of the words.
    await tap(tester, find.byTooltip('시험지 검색'));
    await tester.enterText(find.byType(TextField), '응용역학개론 2026');
    await tester.pumpAndSettle();
    expect(
      find.text(
        total(
          bank.papers.where((p) => p.subject == 'mechanics' && p.year == 2026),
        ),
      ),
      findsOneWidget,
    );
    expect(find.byType(Tab), findsNothing);

    // Another exam, here from a restored backup, starts from its own papers.
    final other = await StudyController.load(MemoryStorage(), bank);
    await other.configureExam('realtor-stage2', ['realtor-stage2']);
    await c.restore(other.export());
    await tester.pumpAndSettle();
    expect(find.text('내 시험 · 공인중개사 2차'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text(total(c.myPapers)), findsOneWidget);
    expect(find.text('기출 해설집'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('subject tabs, sources and swipes narrow the library', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('computer-9', ['national', 'local']);
    await open(tester, c);
    await tab(tester, 1);
    Iterable<StudyPaper> mine(String subject, [String? source]) =>
        c.myPapers.where(
          (p) => p.subject == subject && (source == null || p.source == source),
        );
    expect(
      find.text('${c.myPapers.map((p) => p.year).reduce(max)}년'),
      findsOneWidget,
    );
    await tap(tester, find.widgetWithText(Tab, '영어'));
    expect(find.text(total(mine('english'))), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, '지방직'));
    expect(find.text(total(mine('english', 'local'))), findsOneWidget);

    // The source stays while moving between subjects.
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(-250, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text(total(mine('history', 'local'))), findsOneWidget);
    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(250, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text(total(mine('english', 'local'))), findsOneWidget);

    // Back closes the search and returns to the same tab.
    await tap(tester, find.byTooltip('시험지 검색'));
    await tester.enterText(find.byType(TextField), '없는 시험지');
    await tester.pumpAndSettle();
    expect(find.text('‘없는 시험지’에 맞는 시험지가 없어요.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text(total(mine('english', 'local'))), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('every paper has a known kind of exam', () {
    for (final p in bank.papers) {
      expect(examKinds, contains(p.examKind), reason: p.id);
    }
  });

  testWidgets('without an exam the library shows all and offers the picker', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await open(tester, c);
    await tab(tester, 1);
    expect(find.text(total(bank.papers)), findsOneWidget);
    expect(find.text('모든 시험'), findsNothing);
    await tap(tester, find.text('내 시험을 골라 맞는 자료만 보기'));
    expect(find.text('어떤 시험을 준비하세요?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('question finder shares the scope and forgets an old query', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('hann-advanced', ['hann']);
    await open(tester, c, height: 3000);
    await tab(tester, 1);
    final finder = find.text('예제·즐겨찾기 문항으로 찾아보기');
    await tap(tester, finder);
    expect(find.text('100문항 중 20문항 풀기'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, '자격증 전체'));
    final all = bank.questions
        .where((q) => q.official && c.inExamScope(q, ExamScope.category))
        .length;
    expect(find.text('$all문항 중 20문항 풀기'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '없는 검색어 zzz');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('조건에 맞는 문제가 없습니다.'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.text('자격증 전체'), findsOneWidget);
    await chooseScope(tester, '모든 시험');
    await tester.scrollUntilVisible(
      finder,
      2000,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 200,
    );
    await tap(tester, finder);
    expect(find.text('조건에 맞는 문제가 없습니다.'), findsNothing);
    expect(chosen(tester, '모든 시험'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shelf and review count the other exam and open it', (
    tester,
  ) async {
    final c = await twoExams();
    await c.configureExam('civil-9', ['local']);
    final before = c.export();
    final civil = paper('mechanics', 'local');
    final realtor = bank.papers.firstWhere((p) => p.source == 'realtor-stage1');
    await open(tester, c, height: 2000);
    await tab(tester, 2);
    expect(find.text('전체 1'), findsOneWidget);
    expect(find.text(civil.title), findsOneWidget);
    expect(find.text(realtor.title), findsNothing);
    await tap(tester, find.text('다른 시험 1권 보기'));
    expect(find.text(realtor.title), findsOneWidget);
    await tap(tester, find.text('다른 시험 접기'));
    expect(find.text(realtor.title), findsNothing);

    await tab(tester, 3);
    for (final label in ['오답', '오늘 복습', '즐겨찾기']) {
      await tap(tester, find.widgetWithText(ChoiceChip, '$label 1'));
      expect(find.text('이번에 1문제'), findsOneWidget);
      await tap(tester, find.text('다른 시험 1문제 보기'));
      expect(find.widgetWithText(ChoiceChip, '$label 2'), findsOneWidget);
      await tap(tester, find.text('내 시험만 보기'));
    }
    expect(c.export(), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home counts other reviews and names another exam to resume', (
    tester,
  ) async {
    final c = await twoExams();
    await c.configureExam('civil-9', ['local']);
    await open(tester, c, height: 2000);
    expect(find.text('오늘 복습 1문제'), findsOneWidget);
    expect(find.textContaining('다른 시험 · '), findsOneWidget);
    expect(find.text('이어 풀기'), findsOneWidget);
    expect(find.textContaining('9급 일반토목 '), findsOneWidget);
    await tap(tester, find.text('다른 시험 복습 1문제 보기'));
    expect(find.widgetWithText(ChoiceChip, '오늘 복습 2'), findsOneWidget);

    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, '오늘 복습 1'), findsOneWidget);
    await tab(tester, 0);
    expect(find.textContaining('다른 시험 · '), findsNothing);
    expect(find.text('실전 모의고사'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unfinished mock stays reachable from a civil exam', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final mock = buildTimedExams(bank).firstWhere((m) => m.available);
    await c.startMock(mock);
    // The bank has no mock exam for this track.
    await c.configureExam('nursing-8', ['local']);
    await open(tester, c, height: 1600);
    expect(find.text('진행 중인 모의고사가 있어요'), findsOneWidget);
    await tap(tester, find.text('실전 모의고사'));
    expect(find.text('모의고사 이어 풀기'), findsOneWidget);
    expect(find.text('모의고사 시작'), findsNothing);
    expect(find.textContaining('8급 간호 모의고사는 아직 없어요'), findsOneWidget);
    await tap(tester, find.text('채점하지 않고 답안 보관'));
    expect(find.textContaining('미채점 보관'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.text('지난 모의고사 기록'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mock exams of my exam come first', (tester) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('hann-advanced', ['hann']);
    await open(tester, c);
    await tap(tester, find.text('실전 모의고사'));
    final first = buildTimedExams(bank)
        .firstWhere((m) => m.profile == 'hann-advanced');
    expect(find.text(first.title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('samples of my subjects count as mine', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('civil-9', ['local']);
    for (final q in bank.questions.where((q) => !q.official)) {
      expect(c.matchesMyExam(q), c.examSubjects.contains(q.subject));
    }
  });
}
