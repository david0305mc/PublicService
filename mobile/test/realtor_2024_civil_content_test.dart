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
  test('2024 complete first stage restores eighty answers and accepts each official question67 choice', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage1-A-'),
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
    expect(exam.questions[66].key, [0, 1, 2, 3, 4]);
    for (final accepted in [0, 1, 2, 3, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final realty = c.myPapers.singleWhere(
        (p) => p.year == 2024 && p.subject == 'realtor-realty',
      );
      final civil = c.myPapers.singleWhere(
        (p) => p.year == 2024 && p.subject == 'realtor-civil',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2023 && p.subject == 'realtor-civil',
      );
      for (final paper in [realty, civil, older]) {
        expect(paper.questions, hasLength(40));
        await c.openPaper(paper);
        await c.answer(paper.first, paper.first.key.first, 'sure');
        await c.next();
      }
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      for (var i = 0; i < 80; i++) {
        await c.moveMock(i);
        await c.chooseMockAnswer(
          i == 66 ? accepted : exam.questions[i].key.first,
        );
      }
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'], hasLength(80));
      expect(reopened.activeMock!['answers'][exam.questions[66].id], accepted);
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(reopened.export());
      expect(restored.activeMock!['answers'], reopened.activeMock!['answers']);
      await restored.finishMock();
      expect(restored.activeMock, isNull);
      expect(restored.mockHistory.single['score'], 100);
      expect(restored.mockHistory.single['thresholdMet'], true);
      final results = restored.mockHistory.single['results'] as Map;
      expect(results, hasLength(80));
      expect(results.values.every((r) => r['correct'] == true), true);
      expect(restored.attempts, hasLength(83));
      final submitted = await StudyController.load(MemoryStorage(), bank);
      await submitted.restore(restored.export());
      expect(submitted.mockHistory.single['score'], 100);
      expect(submitted.attempts, hasLength(83));
      expect(submitted.activeMock, isNull);
      for (final paper in [realty, civil, older]) {
        expect(submitted.paperCheckpoint(paper)!['index'], 1);
      }
    }
  });
  testWidgets(
    '2024 civil continued clauses and long dates render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [43, 44, 56, 63, 67, 72, 75, 77, 78, 79, 80]) {
        final q = bank.byId['realtor-35-stage1-A-$n']!;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: PaperHtml(q.body)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
