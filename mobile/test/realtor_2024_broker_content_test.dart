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
  test('2024 broker restores thirty nine answers and never unlocks a paper with pending33 and public law', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final current = c.myPapers.singleWhere(
      (p) => p.year == 2024 && p.subject == 'realtor-broker',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2023 && p.subject == 'realtor-broker',
    );
    expect(current.questions, hasLength(39));
    expect(current.partiallyReviewed, true);
    expect(bank.byId.containsKey('realtor-35-stage2-session1-A-33'), false);
    expect(current.questions.last.data['number'], 40);
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(current);
    for (var i = 0; i < current.questions.length; i++) {
      await c.answer(
        current.questions[i],
        current.questions[i].key.first,
        'sure',
      );
      if (i < current.questions.length - 1) await c.next();
    }
    final reopened = await StudyController.load(storage, bank);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.attempts, hasLength(40));
    expect(restored.attempts.every((a) => a['correct'] == true), true);
    expect(restored.paperCheckpoint(current)!['index'], 38);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    final exams = buildTimedExams(bank);
    final partial = exams.singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage2-session1-A-'),
    );
    expect(partial.expected, 80);
    expect(partial.minutes, 100);
    expect(partial.questions, hasLength(39));
    expect(partial.available, false);
    await expectLater(restored.startMock(partial), throwsStateError);
    expect(restored.activeMock, isNull);
    final complete = exams.singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-34-stage2-session1-A-'),
    );
    expect(complete.questions, hasLength(80));
    expect(complete.available, true);
    final first = exams.singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage1-A-'),
    );
    expect(first.available, true);
    expect(first.questions, hasLength(80));
    expect(first.questions[66].key, [0, 1, 2, 3, 4]);
  });
  testWidgets(
    '2024 broker continued choices boundary question40 and long legal clauses render on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [4, 8, 10, 13, 17, 20, 24, 25, 29, 31, 34, 36, 39, 40]) {
        final q = bank
            .byId['realtor-35-stage2-session1-A-${n.toString().padLeft(2, '0')}']!;
        expect(q.body, isNot(contains('제2과목')));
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
