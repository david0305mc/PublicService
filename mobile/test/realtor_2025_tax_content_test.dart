import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;
import 'unsplit_bank.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test(
    '2025 final forty restore fifty-minute mock and keep both year checkpoints',
    () async {
      expect(
        bank.byId.values.where((q) => q.id.startsWith('realtor-36-')),
        hasLength(200),
      );
      final exam = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.id.startsWith('realtor-36-stage2-session2-A-'),
      );
      expect(exam.available, true);
      expect(exam.minutes, 50);
      expect(exam.questions, hasLength(40));
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2025 && p.subject == 'realtor-disclosure-tax',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2024 && p.subject == 'realtor-disclosure-tax',
      );
      for (final paper in [current, older]) {
        await c.openPaper(paper);
        await c.answer(paper.first, paper.first.key.first, 'sure');
        await c.next();
      }
      await c.startMock(exam);
      for (var i = 0; i < 40; i++) {
        await c.moveMock(i);
        await c.chooseMockAnswer(exam.questions[i].key.first);
      }
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(reopened.export());
      expect(restored.activeMock!['answers'], hasLength(40));
      await restored.finishMock();
      expect(restored.mockHistory.single['score'], 100);
      expect(restored.mockHistory.single['thresholdMet'], true);
      expect(restored.attempts, hasLength(42));
      final submitted = await StudyController.load(MemoryStorage(), bank);
      await submitted.restore(restored.export());
      expect(submitted.mockHistory.single['score'], 100);
      expect(submitted.activeMock, isNull);
      expect(submitted.paperCheckpoint(current)!['index'], 1);
      expect(submitted.paperCheckpoint(older)!['index'], 1);
      final incomplete = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.id.startsWith('realtor-35-stage2-session1-A-'),
      );
      expect(incomplete.available, false);
    },
  );
  testWidgets(
    '2025 tax corrected combinations and burdened gift render at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [
        2,
        4,
        5,
        9,
        10,
        11,
        14,
        15,
        18,
        24,
        26,
        29,
        30,
        31,
        32,
        33,
        36,
        37,
        38,
        39,
        40,
      ]) {
        final q = bank
            .byId['realtor-36-stage2-session2-A-${n.toString().padLeft(2, '0')}']!;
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
      expect(
        bank.byId['realtor-36-stage2-session2-A-40']!.authored['options'][1],
        '1억원',
      );
    },
  );
}
