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

  Future<StudyController> admin([MemoryStorage? storage]) async {
    final c = await StudyController.load(storage ?? MemoryStorage(), bank);
    await c.configureExam('general-admin-9', ['national']);
    return c;
  }

  test('every exam gets ten finished questions of its own', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    for (final track in bank.tracks) {
      await c.configureExam(
        track['id'] as String,
        examSourcesOf(track).toList(),
      );
      final set = c.pickQuick(random: Random(1));
      expect(set, hasLength(quickCount), reason: '${track['id']}');
      expect(set.map((q) => q.id).toSet(), hasLength(quickCount));
      for (final q in set) {
        expect(
          c.matchesMyExam(q) && (q.official || q.technicalPractice),
          isTrue,
        );
        expect(q.key, isNotEmpty);
        expect(q.data['partialReview'], isNot(true));
      }
    }
  });

  test('subjects take turns and unseen questions come first', () async {
    final c = await admin();
    final counts = <String, int>{};
    for (final q in c.pickQuick(random: Random(3))) {
      counts[q.subject] = (counts[q.subject] ?? 0) + 1;
    }
    expect(counts.values, everyElement(2));
    expect(counts, hasLength(5));
    expect(
      c.pickQuick(subject: 'korean').every((q) => q.subject == 'korean'),
      isTrue,
    );
    // Only one Korean question is left unseen, one was studied long ago.
    final korean = c.quickPool.where((q) => q.subject == 'korean').toList();
    for (final q in korean.skip(1)) {
      c.progress[q.id] = {'lastStudied': '2026-12-30'};
    }
    c.progress[korean[5].id] = {'lastStudied': '2026-01-01'};
    expect(c.pickQuick(subject: 'korean').take(2).map((q) => q.id), [
      korean.first.id,
      korean[5].id,
    ]);
  });

  test('recent years are likelier and history can be left out', () async {
    final c = await admin();
    final years = [
      for (var i = 0; i < 60; i++)
        for (final q in c.pickQuick(random: Random(i))) q.year,
    ];
    double mean(Iterable<int> v) => v.reduce((a, b) => a + b) / v.length;
    expect(mean(years), greaterThan(mean(c.quickPool.map((q) => q.year)) + .3));
    expect(years.toSet().length, greaterThan(5));
    await c.setSkipsHistory(true);
    expect(c.pickQuick().map((q) => q.subject), isNot(contains('history')));
    // The choice is about the 9급 exam, not the history certificate.
    final history = bank.tracks.firstWhere(
      (t) =>
          examCategoryOf(t) != ExamCategory.civil &&
          examSubjectsOf(t).contains('history'),
      orElse: () => const {},
    );
    if (history.isNotEmpty) {
      await c.configureExam(
        history['id'] as String,
        examSourcesOf(history).toList(),
      );
      expect(c.pickQuick(), hasLength(quickCount));
    }
  });

  test(
    'an open paper returns after a quick set and survives a restart',
    () async {
      final storage = MemoryStorage();
      final c = await admin(storage);
      final paper = c.bank.papers.firstWhere((p) => c.matchesMyExam(p.first));
      await c.openPaper(paper);
      final first = c.sessionQuestions.first;
      await c.answer(first, first.key.first, 'sure');
      await c.next();
      await c.start(c.pickQuick(), label: '바로 10문제', mode: 'quick');
      // Starting another set keeps the way back.
      await c.start(c.pickQuick(), label: '바로 10문제', mode: 'quick');
      final again = await StudyController.load(storage, bank);
      expect(parseState(again.export())['mobileSession']['returnTo'], paper.id);
      for (var i = 0; i < quickCount; i++) {
        await again.next();
      }
      expect(again.session!['paperId'], paper.id);
      expect(again.session!['index'], 1);
      expect(again.session!['answers'], hasLength(1));
      expect(again.canResume, isTrue);
    },
  );

  testWidgets('home starts, finishes and leaves a quick set', (tester) async {
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await admin();
    final paper = c.bank.papers.firstWhere((p) => c.matchesMyExam(p.first));
    await c.openPaper(paper);
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    expect(find.text('이어 풀기'), findsOneWidget);
    await tester.tap(find.text('바로 10문제 풀기'));
    await tester.pumpAndSettle();
    // No question about replacing the paper.
    expect(find.text('새 학습을 시작할까요?'), findsNothing);
    expect(find.textContaining('· 1/10'), findsOneWidget);
    for (var i = 0; i < quickCount; i++) {
      final q = c.sessionQuestions[i];
      await c.answer(
        q,
        i == 0 ? [0, 1].firstWhere((v) => !q.key.contains(v)) : q.key.first,
        'sure',
      );
      if (i < quickCount - 1) await c.next();
    }
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('학습 마치기'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('학습 마치기'));
    await tester.pumpAndSettle();
    expect(find.text('학습 결과'), findsOneWidget);
    expect(find.text('90점'), findsOneWidget);
    // Retrying the wrong answer still works with a paper waiting behind it.
    await tester.tap(find.text('오답만 다시 풀기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('· 1/1'), findsOneWidget);
    expect(c.session!['returnTo'], paper.id);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('one subject can be chosen, and no exam asks for one', (
    tester,
  ) async {
    final c = await admin();
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    expect(find.text('문제 고르기'), findsOneWidget);
    await tester.tap(find.text('한 과목만'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('행정법총론').last);
    await tester.pumpAndSettle();
    expect(c.session!['label'], '바로 10문제 · 행정법총론');
    expect(c.sessionQuestions.map((q) => q.subject).toSet(), hasLength(1));
    await tester.pumpWidget(const SizedBox());

    final fresh = await StudyController.load(MemoryStorage(), bank);
    await tester.pumpWidget(
      MaterialApp(
        home: Home(key: UniqueKey(), controller: fresh),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('바로 10문제 풀기'));
    await tester.pumpAndSettle();
    expect(find.byType(ExamPicker), findsOneWidget);
    expect(fresh.session, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
