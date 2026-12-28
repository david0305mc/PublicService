import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.load();
  });
  test('2024 realty restores forty practice answers independently and keeps partial timed paper locked', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2024 && p.subject == 'realtor-realty',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2023 && p.subject == 'realtor-realty',
    );
    expect(paper.questions, hasLength(40));
    expect(paper.partiallyReviewed, false);
    expect(bank.byId['realtor-34-stage1-A-29']!.key, [3]);
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(paper);
    for (var i = 0; i < 40; i++) {
      await c.answer(paper.questions[i], paper.questions[i].key.first, 'sure');
      if (i < 39) {
        await c.next();
      }
    }
    final reopened = await StudyController.load(storage, bank);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.attempts, hasLength(41));
    expect(restored.attempts.every((a) => a['correct'] == true), true);
    expect(restored.paperCheckpoint(paper)!['index'], 39);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    final exams = buildTimedExams(bank);
    final current = exams.singleWhere(
      (e) => e.questions.first.id.startsWith('realtor-35-stage1-A-'),
    );
    expect(current.questions, hasLength(40));
    expect(current.expected, 80);
    expect(current.minutes, 100);
    expect(current.available, false);
    await expectLater(restored.startMock(current), throwsStateError);
    expect(restored.activeMock, isNull);
    final complete = exams.singleWhere(
      (e) => e.questions.first.id.startsWith('realtor-34-stage1-A-'),
    );
    expect(complete.available, true);
    expect(complete.questions, hasLength(80));
    await restored.startMock(complete);
    expect(restored.activeMock, isNotNull);
  });
  testWidgets(
    '2024 continued choices demand fractions and six-column risk table render on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [3, 11, 18, 23, 24, 25, 28, 29, 32, 33, 37]) {
        final q =
            bank.byId['realtor-35-stage1-A-${n.toString().padLeft(2, '0')}']!;
        if (n == 11) {
          expect(q.body, contains('<math'));
          expect(q.body, contains('<mfrac>'));
        }
        if (n == 24) {
          expect(q.body, contains('<table'));
        }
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
