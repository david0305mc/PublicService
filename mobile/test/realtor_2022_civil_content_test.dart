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

  test('2022 first stage restores eighty answers and grades both multiple-answer keys', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-33-stage1-A-'),
    );
    expect(exam.available, true);
    expect(exam.minutes, 100);
    expect(exam.questions, hasLength(80));
    expect(
      exam.questions.take(40).every((q) => q.subject == 'realtor-realty'),
      true,
    );
    expect(
      exam.questions.skip(40).every((q) => q.subject == 'realtor-civil'),
      true,
    );
    expect(exam.questions[55].key, [2, 4]);
    expect(exam.questions[9].key, [0, 1, 2, 3, 4]);
    expect(exam.questions[57].key, [0]);
    expect(exam.questions[64].key, [2]);
    for (final dual in [2, 4]) {
      for (final all in [0, 1, 2, 3, 4]) {
        final storage = MemoryStorage();
        final c = await StudyController.load(storage, bank);
        await c.configureExam('realtor-stage1', ['realtor-stage1']);
        final broker = c.myPapers.singleWhere(
          (p) => p.year == 2022 && p.subject == 'realtor-realty',
        );
        final public = c.myPapers.singleWhere(
          (p) => p.year == 2022 && p.subject == 'realtor-civil',
        );
        final older = c.myPapers.singleWhere(
          (p) => p.year == 2021 && p.subject == 'realtor-civil',
        );
        for (final p in [broker, public, older]) {
          expect(p.questions, hasLength(40));
          await c.openPaper(p);
          await c.answer(p.first, p.first.key.first, 'sure');
          await c.next();
        }
        await c.setStatusOption(StatusOption.exclude, false);
        await c.startMock(exam);
        for (var i = 0; i < 80; i++) {
          await c.moveMock(i);
          await c.chooseMockAnswer(
            i == 55
                ? dual
                : i == 9
                ? all
                : exam.questions[i].key.first,
          );
        }
        await c.pauseMock();
        final reopened = await StudyController.load(storage, bank);
        expect(reopened.activeMock!['answers'], hasLength(80));
        expect(reopened.activeMock!['answers'][exam.questions[55].id], dual);
        expect(reopened.activeMock!['answers'][exam.questions[9].id], all);
        for (final p in [broker, public, older]) {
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
        expect(results, hasLength(80));
        expect(results.values.every((r) => r['correct'] == true), true);
        expect(restored.attempts, hasLength(83));
        for (final p in [broker, public, older]) {
          expect(restored.paperCheckpoint(p)!['index'], 1);
        }
        final submitted = await StudyController.load(MemoryStorage(), bank);
        await submitted.restore(restored.export());
        expect(submitted.mockHistory.single['score'], 100);
        expect(submitted.attempts, hasLength(83));
        expect(submitted.activeMock, isNull);
        for (final p in [broker, public, older]) {
          expect(submitted.paperCheckpoint(p)!['index'], 1);
        }
      }
    }
  });
  testWidgets(
    '2022 civil continued boxes and lease thresholds render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [50, 56, 57, 64, 65, 71, 76, 77, 78]) {
        final q = bank.questions.singleWhere(
          (q) => q.id == 'realtor-33-stage1-A-$n',
        );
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
