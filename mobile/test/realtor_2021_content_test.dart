import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:html/parser.dart' as html;

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.load();
  });
  test('2021 realty accepts both question22 choices and separates year checkpoints', () async {
    for (final answer in [1, 3]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2021 && p.subject == 'realtor-realty',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2020 && p.subject == 'realtor-realty',
      );
      expect(current.questions, hasLength(40));
      expect(current.questions[21].key, [1, 3]);
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(current);
      for (var i = 0; i < 21; i++) {
        await c.next();
      }
      await c.answer(current.questions[21], answer, 'sure');
      await c.next();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.attempts.last['correct'], true);
      expect(reopened.paperCheckpoint(current)!['index'], 22);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      final exam = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.year == 2021 && p.profile == 'realtor-stage1',
      );
      expect(exam.expected, 80);
      expect(exam.minutes, 100);
      expect(exam.available, false);
      await expectLater(reopened.startMock(exam), throwsStateError);
      expect(reopened.activeMock, isNull);
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(reopened.export());
      expect(restored.paperCheckpoint(current)!['index'], 22);
      expect(restored.paperCheckpoint(older)!['index'], 1);
    }
  });
  testWidgets('2021 source tables and native fraction render at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in [6, 8, 19, 24, 26]) {
      final q = bank.questions.singleWhere(
        (q) =>
            q.id == 'realtor-32-stage1-A-${number.toString().padLeft(2, '0')}',
      );
      if ([19, 24, 26].contains(number)) {
        final table = html.parse(q.body).querySelector('table')!;
        expect(
          table.querySelectorAll('th,td'),
          hasLength(
            number == 19
                ? 18
                : number == 24
                ? 12
                : 40,
          ),
        );
      } else {
        expect(q.body, contains('math'));
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PaperHtml), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
