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

  testWidgets('catalog adapts to width and keeps selections while browsing', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await open(tester, c, scale: 1);
    await tab(tester, 1);
    int columns() =>
        (tester.widget<SliverGrid>(find.byType(SliverGrid).first).gridDelegate
                as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount;
    for (final (width, count) in [(360, 3), (760, 6), (600, 5), (412, 4)]) {
      tester.view.physicalSize = Size(width.toDouble(), 900);
      await tester.pumpAndSettle();
      expect(columns(), count);
    }
    Future<void> pick(String value) =>
        tap(tester, find.widgetWithText(ChoiceChip, value));
    await pick('공무원');
    await pick('9급');
    await pick('국가직');
    await pick('일반토목');
    await pick('응용역학개론');
    await tap(tester, find.byTooltip('시험지 검색'));
    await tester.enterText(find.byType(TextField), 'no-match');
    await tester.pumpAndSettle();
    expect(find.textContaining('조건에 맞는 수록'), findsOneWidget);
    await tap(tester, find.byTooltip('검색 닫기'));
    await tab(tester, 0);
    await tab(tester, 1);
    expect(chosen(tester, '일반토목'), isTrue);
    expect(
      find.text(
        total(
          bank.papers.where(
            (p) => p.source == 'national' && p.subject == 'mechanics',
          ),
        ),
      ),
      findsOneWidget,
    );
    await tap(tester, find.byTooltip('큰 표지'));
    expect(columns(), 2);
    await tap(tester, find.byTooltip('목록'));
    expect(find.byType(SliverGrid), findsNothing);
    await pick('자격증');
    expect(find.widgetWithText(ChoiceChip, '국가직'), findsNothing);
    await pick('한능검');
    expect(
      find.text(total(bank.papers.where((p) => p.source == 'hann'))),
      findsOneWidget,
    );
    await tap(tester, find.byTooltip('필터 초기화'));
    expect(find.text(total(bank.papers)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('library narrows to my exam and widens on request', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('civil-9', ['local']);
    await open(tester, c);
    await tab(tester, 1);
    expect(chosen(tester, '내 시험 · 9급 일반토목'), isTrue);
    expect(find.text(total(c.myPapers)), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, '공무원 전체'));
    final civil = bank.papers.where((p) => p.program == 'civil-service');
    expect(find.text(total(civil)), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, '모든 시험'));
    expect(find.text(total(bank.papers)), findsOneWidget);

    await tap(tester, find.widgetWithText(ChoiceChip, '2026년'));
    await tap(tester, find.byTooltip('시험지 검색'));
    await tester.enterText(find.byType(TextField), '응용역학');
    await tester.pumpAndSettle();
    expect(chosen(tester, '2026년'), isTrue);

    // Another exam, here from a restored backup, starts from its own papers.
    final other = await StudyController.load(MemoryStorage(), bank);
    await other.configureExam('realtor-stage2', ['realtor-stage2']);
    await c.restore(other.export());
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(chosen(tester, '내 시험 · 공인중개사 2차'), isTrue);
    expect(find.widgetWithText(ChoiceChip, '자격증 전체'), findsOneWidget);
    expect(find.byTooltip('검색 닫기'), findsNothing);
    expect(find.text('응용역학'), findsNothing);
    expect(find.text(total(c.myPapers)), findsOneWidget);
    expect(find.text('공식 문제지와 함께 보는 기출 해설집'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('history learners see both ways to solve every round', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('hann-advanced', ['hann']);
    await open(tester, c);
    await tab(tester, 1);
    expect(find.text('앱에서 바로 풀기 · 80·81회'), findsOneWidget);
    final entry = find.text('문제지 보며 풀기 · 55·57~79회');
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    // The sheets are decoded outside the fake clock.
    for (var i = 0; i < 50 && find.text('심화').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(chosen(tester, '한능검'), isTrue);
    expect(chosen(tester, '심화'), isTrue);
    await tester.scrollUntilVisible(find.textContaining('제79회'), 200);
    expect(find.textContaining('제79회'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    await tap(tester, find.widgetWithText(ChoiceChip, '자격증 전체'));
    expect(find.textContaining('문제지 보며 풀기'), findsNothing);
    expect(tester.takeException(), isNull);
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
    expect(chosen(tester, '자격증 전체'), isTrue);
    await tap(tester, find.widgetWithText(ChoiceChip, '모든 시험'));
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

  testWidgets('shelf searches, switches covers and edits without losing work', (
    tester,
  ) async {
    final c = await twoExams();
    await open(tester, c, scale: 1, height: 1400);
    await tab(tester, 2);
    expect(find.text('풀이 중 2'), findsOneWidget);
    final paper = c.savedPapers.last;
    final checkpoint = c.paperCheckpoint(paper)!;
    final added = c.addedAt(paper);
    await tap(tester, find.byTooltip('책장 검색'));
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('조건에 맞는 시험지가 없어요'), findsOneWidget);
    await tap(tester, find.text('필터 초기화'));
    await tap(tester, find.byTooltip('책장 표지 보기'));
    expect(find.byType(SliverGrid), findsOneWidget);
    await tap(tester, find.byTooltip('책장 목록 보기'));
    await tap(tester, find.byTooltip('시험지 메뉴').last);
    await tap(tester, find.text('상단 고정'));
    expect(c.paperPinned(paper), isTrue);
    expect(c.addedAt(paper), added);
    await tap(tester, find.text('편집'));
    await tap(tester, find.text('전체 선택'));
    await tap(tester, find.text('선택 제외'));
    await tap(tester, find.widgetWithText(TextButton, '취소').last);
    expect(c.savedPapers, hasLength(2));
    await tap(tester, find.text('선택 제외'));
    await tap(tester, find.text('제외하기'));
    expect(c.savedPapers, isEmpty);
    expect(c.paperCheckpoint(paper), checkpoint);
    expect(c.paperMistakes(paper), [paper.first]);
    expect(c.attempts, hasLength(2));
    expect(find.text('기출문제 찾아보기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shelf quick start, pin persistence and saved order', (
    tester,
  ) async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final p = paper('mechanics', 'local');
    await c.savePaper(p, true);
    final added = c.addedAt(p);
    await c.pinPaper(p, true);
    await open(tester, c, scale: 1);
    await tab(tester, 2);
    await tap(tester, find.text('학습 시작'));
    expect(c.session!['paperId'], p.id);
    final loaded = await StudyController.load(storage, bank);
    expect(loaded.paperPinned(p), isTrue);
    expect(loaded.addedAt(p), added);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shelf hides completed papers and retries only wrong answers', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final p = paper('mechanics', 'local');
    await c.openPaper(p);
    for (final q in p.questions) {
      final answer = q == p.first
          ? [0, 1, 2, 3].firstWhere((v) => !q.key.contains(v))
          : q.key.first;
      await c.answer(q, answer, 'sure');
      await c.next();
    }
    await open(tester, c, scale: 1);
    await tab(tester, 2);
    expect(find.text('완료 1'), findsOneWidget);
    await tap(tester, find.byTooltip('완료 숨기기'));
    expect(find.text(p.title), findsNothing);
    await tap(tester, find.byTooltip('완료 표시'));
    await tap(tester, find.text('오답 풀기'));
    expect(c.sessionQuestions, [p.first]);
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
    expect(find.text('전체 2'), findsOneWidget);
    expect(find.text(civil.title), findsOneWidget);
    expect(find.text(realtor.title), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, '내 시험'));
    expect(find.text('전체 1'), findsOneWidget);
    expect(find.text(realtor.title), findsNothing);
    await tap(tester, find.widgetWithText(ChoiceChip, '모든 시험'));
    expect(find.text(realtor.title), findsOneWidget);

    await tab(tester, 3);
    for (final label in ['오답', '오늘 복습', '즐겨찾기']) {
      await tap(tester, find.widgetWithText(ChoiceChip, '$label 1'));
      expect(find.text('1문제 복습 시작'), findsOneWidget);
      await tap(tester, find.widgetWithText(ChoiceChip, '모든 시험'));
      expect(find.widgetWithText(ChoiceChip, '$label 2'), findsOneWidget);
      await tap(tester, find.widgetWithText(ChoiceChip, '내 시험'));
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
    await tester.scrollUntilVisible(find.text(first.title), 120, scrollable:find.byType(Scrollable).first);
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
