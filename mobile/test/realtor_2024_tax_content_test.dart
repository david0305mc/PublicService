import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'incomplete_bank.dart';
import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('2024 final session saves submits and restores forty answers and an incomplete first session stays locked', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2024 && p.subject == 'realtor-disclosure-tax',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2023 && p.subject == 'realtor-disclosure-tax',
    );
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage2-session2-A-'),
    );
    expect(exam.available, true);
    expect(exam.expected, 40);
    expect(exam.minutes, 50);
    expect(exam.questions, hasLength(40));
    expect(paper.partiallyReviewed, false);
    await c.startMock(exam);
    for (var i = 0; i < 40; i++) {
      final q = exam.questions[i];
      await c.moveMock(i);
      await c.chooseMockAnswer(q.key.first);
    }
    await c.pauseMock();
    final reopened = await StudyController.load(storage, bank);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.activeMock, isNotNull);
    await restored.finishMock();
    expect(restored.attempts, hasLength(41));
    expect(restored.attempts.every((a) => a['correct'] == true), true);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    bool firstSession(TimedExam p) =>
        p.questions.first.id.startsWith('realtor-35-stage2-session1-A-');
    final whole = buildTimedExams(bank).singleWhere(firstSession);
    expect(whole.questions, hasLength(80));
    expect(whole.available, true);
    final short = withhold(bank, 'realtor-35-stage2-session1-A-33');
    final locked = await StudyController.load(MemoryStorage(), short);
    final partial = buildTimedExams(short).singleWhere(firstSession);
    expect(partial.questions, hasLength(79));
    expect(partial.available, false);
    await expectLater(locked.startMock(partial), throwsStateError);
    expect(locked.activeMock, isNull);
    final first = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage1-A-'),
    );
    expect(first.available, true);
    expect(first.questions[66].key, [0, 1, 2, 3, 4]);
  });
  testWidgets(
    '2024 registration clauses continued choices and capital gains table render at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [
        4,
        5,
        11,
        12,
        15,
        16,
        17,
        20,
        21,
        22,
        25,
        27,
        33,
        34,
        36,
        38,
        40,
      ]) {
        final q = bank
            .byId['realtor-35-stage2-session2-A-${n.toString().padLeft(2, '0')}']!;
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
        bank.byId['realtor-35-stage2-session2-A-40']!.body,
        contains('<table'),
      );
    },
  );
}
