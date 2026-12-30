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
  test('2025 complete second stage session restores eighty answers and preserves subject checkpoints', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-36-stage2-session1-A-'),
    );
    expect(exam.available, true);
    expect(exam.minutes, 100);
    expect(exam.questions, hasLength(80));
    expect(
      exam.questions.take(40).every((q) => q.subject == 'realtor-broker'),
      true,
    );
    expect(
      exam.questions.skip(40).every((q) => q.subject == 'realtor-public-law'),
      true,
    );
    expect(exam.questions.every((q) => q.key.length == 1), true);
    for (final accepted in [exam.questions[66].key.first]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      final realty = c.myPapers.singleWhere(
        (p) => p.year == 2025 && p.subject == 'realtor-broker',
      );
      final civil = c.myPapers.singleWhere(
        (p) => p.year == 2025 && p.subject == 'realtor-public-law',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2024 && p.subject == 'realtor-public-law',
      );
      for (final paper in [realty, civil, older]) {
        expect(paper.questions, hasLength(40));
        await c.openPaper(paper);
        await c.answer(paper.first, paper.first.key.first, 'sure');
        await c.next();
      }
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
    '2025 public continued options and consent ratios render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [42, 45, 47, 49, 51, 52, 55, 57, 63, 65, 70, 72, 80]) {
        final q = bank.byId['realtor-36-stage2-session1-A-$n']!;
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
