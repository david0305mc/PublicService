import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late List<TimedExam> civil;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
    civil = bank.timedExams.where((m) => m.trackId != null).toList();
  });
  TimedExam exam(String track, String title) =>
      civil.singleWhere((m) => m.trackId == track && m.title.startsWith(title));

  test('each 9급 exam is the real five subject paper of one track', () {
    expect(civil, isNotEmpty);
    expect(civil.map((m) => m.id).toSet(), hasLength(civil.length));
    for (final m in civil) {
      final first = m.questions.first;
      expect(m.subjects, hasLength(5), reason: m.id);
      expect(m.subjects.take(3), ['korean', 'english', 'history']);
      expect(m.minutes, first.year <= 2024 ? 100 : 110, reason: m.id);
      for (final q in m.questions) {
        expect(q.year, first.year, reason: m.id);
        expect(q.data['examName'], first.data['examName'], reason: m.id);
      }
      if (m.available) expect(m.questions, hasLength(100), reason: m.id);
    }
    int ready(String track) =>
        civil.where((m) => m.trackId == track && m.available).length;
    expect(ready('general-admin-9'), greaterThanOrEqualTo(28));
    expect(ready('education-admin-9'), greaterThanOrEqualTo(21));
    expect(ready('civil-9'), greaterThanOrEqualTo(17));
    // The 2017 extra recruitment is its own exam.
    expect(
      exam('general-admin-9', '2017년 국가직 9급 추가선발').questions.map((q) => q.id),
      isNot(
        contains(exam('general-admin-9', '2017년 국가직 9급 일반').questions[0].id),
      ),
    );
    // National tax exams have no local tax paper.
    expect(exam('tax-9', '2026년 국가직').subjects.skip(3), ['tax', 'accounting']);
    // Tracks without two major subjects in the bank are left out.
    expect(civil.where((m) => m.trackId == 'electronics-9'), isEmpty);
    expect(civil.where((m) => m.trackId == 'regional9'), isEmpty);
  });

  test('an officially voided question keeps its exam locked', () {
    final m = exam('general-admin-9', '2021년 지방직');
    expect(m.questions.where((q) => q.key.isEmpty), hasLength(1));
    expect(m.available, isFalse);
  });

  test('leaving history out takes its time and questions with it', () {
    for (final m in civil.where((m) => m.available)) {
      final short = m.withoutHistory!;
      expect(short.available, isTrue, reason: m.id);
      expect(short.questions, hasLength(80));
      expect(short.minutes, m.minutes - 20);
      expect(short.subjects, isNot(contains('history')));
      expect(short.withoutHistory, isNull);
    }
    final other = bank.timedExams.where((m) => m.trackId == null);
    expect(other.every((m) => m.withoutHistory == null), isTrue);
  });

  test(
    'a finished 9급 mock is graded by subject and survives a restart',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      final paper = exam('general-admin-9', '2026년 국가직').withoutHistory!;
      final start = DateTime(2026, 12, 30, 10);
      await c.startMock(paper, now: start);
      expect(c.activeMock!['durationMs'], 90 * 60000);
      // Everything right except English, where only seven of twenty are.
      var english = 0;
      for (var i = 0; i < paper.questions.length; i++) {
        final q = paper.questions[i];
        await c.moveMock(i);
        final right = q.subject != 'english' || english++ < 7;
        await c.chooseMockAnswer(
          right
              ? q.key.first
              : [0, 1, 2, 3].firstWhere((v) => !q.key.contains(v)),
          now: start,
        );
      }
      await c.finishMock(now: start.add(const Duration(minutes: 60)));
      final result = c.mockHistory.single;
      expect(result['score'], closeTo((300 + 35) / 4, .001));
      expect(result['subjects']['english']['score'], 35);
      // High average, but one subject below forty.
      expect(result['thresholdMet'], isFalse);

      final again = await StudyController.load(storage, bank);
      expect(again.mockHistory.single['title'], paper.title);
      expect(parseState(again.export())['mobileMockHistory'], hasLength(1));
      expect(
        validSyncValue('mock:${result['id']}', mockSummary(result as Map)),
        isTrue,
      );
    },
  );

  testWidgets(
    'the lobby offers only my track and remembers the history choice',
    (tester) async {
      tester.view.physicalSize = const Size(360, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('welfare-9', ['local']);
      expect(c.offeredMocks.every((m) => m.trackId == 'welfare-9'), isTrue);
      expect(c.offeredMocks.first.questions.first.data['examType'], 'local');
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '9급 사회복지 ${c.offeredMocks.where((m) => m.available).length}회분',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('실전 모의고사'));
      await tester.pumpAndSettle();
      expect(find.text('2026년 지방직 9급 사회복지'), findsOneWidget);
      expect(find.text('110분 · 100/100문항'), findsWidgets);
      expect(find.textContaining('공인중개사'), findsNothing);
      await tester.tap(find.text('한국사 빼고 풀기'));
      await tester.pumpAndSettle();
      expect(find.text('2026년 지방직 9급 사회복지 · 한국사 제외'), findsOneWidget);
      expect(find.text('90분 · 80/80문항'), findsWidgets);
      expect((await StudyController.load(storage, bank)).skipsHistory, isTrue);
      await tester.tap(find.text('모의고사 시작').first);
      await tester.pumpAndSettle();
      expect(find.text('모의고사 · 1/80'), findsOneWidget);
      expect(c.activeMock!['title'], '2026년 지방직 9급 사회복지 · 한국사 제외');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('without an exam the lobby points to choosing one', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    expect(c.offeredMocks.any((m) => m.trackId != null), isFalse);
    await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
    await tester.pumpAndSettle();
    expect(find.textContaining('홈에서 내 시험을 고르면'), findsOneWidget);
    expect(find.text('한국사 빼고 풀기'), findsNothing);
  });
}
