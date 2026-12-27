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
  test('2022 broker saves 39 original IDs and keeps unresolved question4 out of the mock', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final current = c.myPapers.singleWhere(
      (p) => p.year == 2022 && p.subject == 'realtor-broker',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2021 && p.subject == 'realtor-broker',
    );
    expect(current.questions, hasLength(39));
    expect(current.questions.any((q) => q.id.endsWith('-04')), false);
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(current);
    for (var i = 0; i < 39; i++) {
      await c.answer(
        current.questions[i],
        current.questions[i].key.first,
        'sure',
      );
      if (i < 38) await c.next();
    }
    final reopened = await StudyController.load(storage, bank);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.attempts, hasLength(40));
    expect(restored.attempts.every((a) => a['correct'] == true), true);
    expect(restored.paperCheckpoint(current)!['index'], 38);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-33-stage2-session1-A-'),
    );
    expect(exam.expected, 80);
    expect(exam.minutes, 100);
    expect(exam.questions.length, lessThan(80));
    expect(exam.available, false);
    await expectLater(restored.startMock(exam), throwsStateError);
    expect(restored.activeMock, isNull);
    expect(restored.mockHistory, isEmpty);
  });
  testWidgets('2022 broker continued originals and forms render at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final number in [17, 22, 24, 30, 33, 34, 38, 39, 40]) {
      final q = bank.questions.singleWhere(
        (q) =>
            q.id ==
            'realtor-33-stage2-session1-A-${number.toString().padLeft(2, '0')}',
      );
      expect(q.body, isNotEmpty);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
