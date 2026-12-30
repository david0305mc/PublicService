import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });

  test('2023 final forty restore and submit separately from first session and older years', () async {
    for (final accepted in [1, 4]) {
      for (final accepted28 in [2, 4]) {
        final exams = buildTimedExams(bank);
        final exam = exams.singleWhere(
          (p) =>
              p.questions.first.id.startsWith('realtor-34-stage2-session2-A-'),
        );
        expect(exam.available, true);
        expect(exam.minutes, 50);
        expect(exam.questions, hasLength(40));
        expect(
          exam.questions.every((q) => q.subject == 'realtor-disclosure-tax'),
          true,
        );
        expect(
          bank.questions.where((q) => q.id.startsWith('realtor-34-')),
          hasLength(200),
        );
        final first = exams.singleWhere(
          (p) =>
              p.questions.first.id.startsWith('realtor-34-stage2-session1-A-'),
        );
        expect(first.available, true);
        expect(first.questions, hasLength(80));
        expect(first.minutes, 100);
        expect(first.questions[33].key, [2]);
        expect(first.questions[39].key, [3]);
        final storage = MemoryStorage();
        final c = await StudyController.load(storage, bank);
        await c.configureExam('realtor-stage2', ['realtor-stage2']);
        final tax = c.myPapers.singleWhere(
          (p) => p.year == 2023 && p.subject == 'realtor-disclosure-tax',
        );
        final public = c.myPapers.singleWhere(
          (p) => p.year == 2023 && p.subject == 'realtor-public-law',
        );
        final older = c.myPapers.singleWhere(
          (p) => p.year == 2022 && p.subject == 'realtor-disclosure-tax',
        );
        for (final p in [tax, public, older]) {
          await c.openPaper(p);
          await c.answer(p.first, p.first.key.first, 'sure');
          await c.next();
        }
        await c.startMock(exam);
        for (var i = 0; i < 40; i++) {
          await c.moveMock(i);
          await c.chooseMockAnswer(
            i == 21
                ? accepted
                : i == 27
                ? accepted28
                : exam.questions[i].key.first,
          );
        }
        await c.pauseMock();
        final reopened = await StudyController.load(storage, bank);
        expect(reopened.activeMock!['answers'], hasLength(40));
        for (final p in [tax, public, older]) {
          expect(reopened.paperCheckpoint(p)!['index'], 1);
        }
        final restored = await StudyController.load(MemoryStorage(), bank);
        await restored.restore(reopened.export());
        expect(
          restored.activeMock!['answers'],
          reopened.activeMock!['answers'],
        );
        await restored.finishMock();
        expect(restored.activeMock, isNull);
        expect(restored.mockHistory.single['score'], 100);
        expect(restored.mockHistory.single['thresholdMet'], true);
        final results = restored.mockHistory.single['results'] as Map;
        expect(results, hasLength(40));
        expect(results.values.every((r) => r['correct'] == true), true);
        expect(restored.attempts, hasLength(43));
        final submitted = await StudyController.load(MemoryStorage(), bank);
        await submitted.restore(restored.export());
        expect(submitted.mockHistory.single['score'], 100);
        expect(submitted.activeMock, isNull);
        expect(submitted.attempts, hasLength(43));
        for (final p in [tax, public, older]) {
          expect(submitted.paperCheckpoint(p)!['index'], 1);
        }
      }
    }
  });

  testWidgets(
    '2023 tax continued text and acquisition table render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [4, 10, 16, 17, 22, 28, 29, 35, 40]) {
        final q = bank.questions.singleWhere(
          (q) =>
              q.id ==
              'realtor-34-stage2-session2-A-${n.toString().padLeft(2, '0')}',
        );
        if (n == 35 || n == 40) expect(q.body, contains('<table'));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: PaperHtml(q.body)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PaperHtml), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
