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

  test('2021 broker restores both question34 keys and every question40 key while keeping partial mock locked', () async {
    for (final dual in [0, 3]) {
      for (final all in [0, 1, 2, 3, 4]) {
        final storage = MemoryStorage();
        final c = await StudyController.load(storage, bank);
        await c.configureExam('realtor-stage1', ['realtor-stage1']);
        final civil = c.myPapers.singleWhere(
          (p) => p.year == 2021 && p.subject == 'realtor-civil',
        );
        await c.openPaper(civil);
        await c.answer(civil.first, civil.first.key.first, 'sure');
        await c.next();
        await c.configureExam('realtor-stage2', ['realtor-stage2']);
        final current = c.myPapers.singleWhere(
          (p) => p.year == 2021 && p.subject == 'realtor-broker',
        );
        final older = c.myPapers.singleWhere(
          (p) => p.year == 2020 && p.subject == 'realtor-broker',
        );
        expect(current.questions, hasLength(40));
        expect(current.questions[33].key, [0, 3]);
        expect(current.questions.last.key, [0, 1, 2, 3, 4]);
        await c.openPaper(older);
        await c.answer(older.first, older.first.key.first, 'sure');
        await c.next();
        await c.openPaper(current);
        for (var i = 0; i < 33; i++) {
          await c.next();
        }
        await c.answer(current.questions[33], dual, 'sure');
        expect(c.attempts.last['correct'], true);
        for (var i = 33; i < 39; i++) {
          await c.next();
        }
        await c.answer(current.questions.last, all, 'sure');
        expect(c.attempts.last['correct'], true);
        final reopened = await StudyController.load(storage, bank);
        expect(reopened.attempts, hasLength(4));
        expect(reopened.attempts.every((a) => a['correct'] == true), true);
        expect(reopened.paperCheckpoint(current)!['index'], 39);
        expect(reopened.paperCheckpoint(older)!['index'], 1);
        expect(reopened.paperCheckpoint(civil)!['index'], 1);
        final exam = buildTimedExams(bank).singleWhere(
          (p) =>
              p.questions.first.id.startsWith('realtor-32-stage2-session1-A-'),
        );
        expect(exam.expected, 80);
        expect(exam.questions, hasLength(40));
        expect(exam.minutes, 100);
        expect(exam.available, false);
        await expectLater(reopened.startMock(exam), throwsStateError);
        expect(reopened.activeMock, isNull);
        final restored = await StudyController.load(MemoryStorage(), bank);
        await restored.restore(reopened.export());
        expect(restored.attempts, hasLength(4));
        expect(restored.attempts.every((a) => a['correct'] == true), true);
        expect(restored.paperCheckpoint(current)!['index'], 39);
        expect(restored.paperCheckpoint(older)!['index'], 1);
        expect(restored.paperCheckpoint(civil)!['index'], 1);
        expect(restored.activeMock, isNull);
        expect(restored.mockHistory, isEmpty);
      }
    }
  });
  testWidgets(
    '2021 broker continued prose and long legal case prompts render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final number in [4, 10, 17, 34, 35, 40]) {
        final q = bank.questions.singleWhere(
          (q) =>
              q.id ==
              'realtor-32-stage2-session1-A-${number.toString().padLeft(2, '0')}',
        );
        expect(q.body, isNotEmpty);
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
