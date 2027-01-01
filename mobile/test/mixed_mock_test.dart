import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });

  test('mixed papers keep subjects, origin, weights and saved order', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final pools = c.mixedExams;
    expect(
      pools.map((e) => e.latest.profile),
      unorderedEquals([
        for (final id in technicalPrograms) '$id-written',
        'hann-advanced',
        'realtor-stage1',
        'realtor-stage2',
        'realtor-stage2',
      ]),
    );
    for (final pool in pools) {
      await c.startMixedMock(pool);
      final ids = c.activeMock!['ids'] as List;
      final rows = ids.map((id) => bank.byId[id]!).toList();
      expect(ids.toSet(), hasLength(pool.latest.expected));
      expect(
        rows.map((q) => q.subject),
        pool.latest.questions.map((q) => q.subject),
      );
      expect(rows.map((q) => q.data['examId']).toSet().length, greaterThan(1));
      if (pool.latest.profile != 'hann-advanced') {
        expect(rows.map((q) => q.year).toSet().length, greaterThan(1));
      }
      await c.chooseMockAnswer(rows.first.key.first);
      await c.pauseMock();
      final restored = await StudyController.load(storage, bank);
      expect(restored.activeMock!['ids'], ids);
      expect(restored.activeMock!['answers'][ids.first], rows.first.key.first);
      await c.change((s) {
        s['mobileMock']['answers'] = {for (final q in rows) q.id: q.key.first};
      });
      await c.finishMock();
      expect(c.mockHistory.last['score'], 100);
      expect(parseState(c.export())['mobileMockHistory'].last['ids'], ids);
    }
  });
  test(
    'manual year ranges respect the track, authority and history exemption',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('general-admin-9', ['national']);
      await c.setSkipsHistory(true);
      final pool = c.mixedExams.firstWhere(
        (p) =>
            p.latest.trackId == 'general-admin-9' &&
            p.latest.questions.first.data['examType'] == 'national',
      );
      final years = pool.origins.toList();
      expect(years.length, greaterThan(2));
      final chosen = {years.last, years[1]};
      await c.startMixedMock(pool, sources: chosen);
      final actual = c.activeMock!;
      final questions = (actual['ids'] as List).map((id) => bank.byId[id]!);
      expect(questions.map((q) => q.year).toSet(), chosen);
      expect(questions.map((q) => q.subject), isNot(contains('history')));
      expect(questions.map((q) => q.data['examType']).toSet(), {'national'});
      expect(
        actual['durationMs'],
        pool.restrict(chosen).latest.minutes * 60000,
      );
      await c.finishMock();
      final summary = c.mockHistory.last;
      expect(
        validSyncValue('mock:${summary['id']}', mockSummary(summary)),
        isTrue,
      );
    },
  );
  testWidgets('random start respects track, authority and history switch', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('general-admin-9', ['national']);
    await c.setSkipsHistory(true);
    await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
    await tester.tap(find.text('랜덤 모의고사'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('랜덤 시작').first);
    await tester.tap(find.text('랜덤 시작').first);
    await tester.pumpAndSettle();
    expect(find.text('모의고사 · 1/80'), findsOneWidget);
    final m = c.activeMock!;
    expect(m['durationMs'], 90 * 60000);
    final rows = (m['ids'] as List).map((id) => bank.byId[id]!);
    expect(rows.map((q) => q.data['examType']).toSet(), {'national'});
    expect(rows.map((q) => q.subject), isNot(contains('history')));
    expect(rows.map((q) => q.year).toSet().length, greaterThan(1));
    await tester.pumpWidget(const SizedBox());
  });
  test('year windows and priority tiers preserve subject counts', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('general-admin-9', ['national']);
    final pool = c.mixedExams.first;
    final first = pool.latest.questions.first.year;
    for (final window in MixWindow.values) {
      final selected = pool.within(window);
      final years = selected.papers.map((p) => p.questions.first.year).toSet();
      expect(years, contains(first));
      if (window != MixWindow.all) {
        expect(years.every((y) => y > first - window.years), true);
      }
      final rows = selected.papers.expand((p) => p.questions).toList();
      final preferred = pool.latest.questions
          .where((q) => q.data['number'] <= 3)
          .toSet();
      expect(preferred, isNotEmpty);
      for (final focus in [MixFocus.wrong, MixFocus.unseen]) {
        final progress = <String, dynamic>{
          for (final q in rows)
            if (focus != MixFocus.unseen || !preferred.contains(q))
              q.id: {'correct': !preferred.contains(q)},
        };
        final draw = selected.draw(
          progress: progress,
          focus: focus,
          random: Random(16),
        );
        expect(draw.toSet(), hasLength(pool.latest.expected));
        expect(draw, containsAll(preferred));
        expect(
          draw.map((q) => q.subject),
          pool.latest.questions.map((q) => q.subject),
        );
        expect(draw.every((q) => years.contains(q.year)), true);
        expect(draw.every((q) => q.data['examType'] == 'national'), true);
      }
    }
  });
  test('custom mixed sessions keep settings through export and compare only earlier matches', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final pool = c.mixedExams.firstWhere(
      (p) => p.latest.profile == 'hann-advanced',
    );
    for (final mode in [MixFocus.unseen, MixFocus.even, MixFocus.unseen]) {
      await c.startMixedMock(pool, focus: mode, window: MixWindow.recent3);
      final run = c.activeMock!;
      expect(run['title'], contains('최근 3개년'));
      expect(run['title'], contains(mode.label));
      expect(parseState(c.export())['mobileMock']['paperId'], run['paperId']);
      final q = bank.byId[run['ids'].first]!;
      await c.chooseMockAnswer(q.key.first);
      await c.finishMock(now: DateTime(2028, 1, c.mockHistory.length + 1));
    }
    final first = c.mockHistory.first;
    expect(c.previousMock(first), isNull);
    expect(c.previousMock(c.mockHistory[1]), isNull);
    expect(c.previousMock(c.mockHistory.last)?['id'], first['id']);
    expect(c.mockMisses(first), hasLength(49));
    expect(
      c.mockMisses(first).map((q) => q.id),
      isNot(contains(first['ids'].first)),
    );
  });
  testWidgets(
    'random settings apply before starting and the weakest area opens review',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('hann-advanced', ['hann']);
      await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
      await tester.tap(find.text('랜덤 모의고사'));
      await tester.pumpAndSettle();
      Future<void> press(String text) async {
        final finder = find.text(text).first;
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await press('전체 · 고르게');
      await press('최근 5개년');
      await press('오답 우선');
      await press('설정 적용');
      expect(find.text('최근 5개년 · 오답 우선'), findsOneWidget);
      expect(c.activeMock, isNull);
      await press('랜덤 시작');
      expect(c.activeMock!['title'], contains('오답 우선'));
      await tester.pumpWidget(const SizedBox());
      await c.finishMock();
      await tester.pumpWidget(
        MaterialApp(
          home: MockResultScreen(
            controller: c,
            result: Map<String, dynamic>.from(c.mockHistory.last),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('정답률이 가장 낮은 시대'), findsOneWidget);
      await press('출제 회차별 정답 수');
      expect(find.text('2026년 · 제81회'), findsOneWidget);
      expect(find.text('2026년 · 제80회'), findsOneWidget);
      await press('출제 회차별 정답 수');
      await tester.scrollUntilVisible(
        find.text('오답·미응답 50문항 다시 풀기'),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      await press('오답·미응답 50문항 다시 풀기');
      expect(c.session!['ids'], c.mockHistory.last['ids']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
