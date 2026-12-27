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
  test('2023 civil forty restore separately while unresolved realty29 locks the timed exam', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2023 && p.subject == 'realtor-civil',
    );
    final realty = c.myPapers.singleWhere(
      (p) => p.year == 2023 && p.subject == 'realtor-realty',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2022 && p.subject == 'realtor-civil',
    );
    expect(paper.questions, hasLength(40));
    expect(paper.first.id, 'realtor-34-stage1-A-41');
    expect(paper.partiallyReviewed, false);
    expect(realty.questions, hasLength(39));
    expect(realty.partiallyReviewed, true);
    for (final p in [realty, older]) {
      await c.openPaper(p);
      await c.answer(p.first, p.first.key.first, 'sure');
      await c.next();
    }
    await c.openPaper(paper);
    for (var i = 0; i < 40; i++) {
      await c.answer(paper.questions[i], paper.questions[i].key.first, 'sure');
      if (i < 39) await c.next();
    }
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.attempts, hasLength(42));
    expect(reopened.attempts.every((a) => a['correct'] == true), true);
    expect(reopened.paperCheckpoint(paper)!['index'], 39);
    for (final p in [realty, older]) {
      expect(reopened.paperCheckpoint(p)!['index'], 1);
    }
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.attempts, hasLength(42));
    expect(restored.paperCheckpoint(paper)!['index'], 39);
    final mock = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-34-stage1-A-'),
    );
    expect(mock.questions, hasLength(79));
    expect(mock.expected, 80);
    expect(mock.minutes, 100);
    expect(mock.available, false);
    await expectLater(restored.startMock(mock), throwsStateError);
    expect(restored.activeMock, isNull);
    expect(bank.byId.containsKey('realtor-34-stage1-A-29'), false);
  });
  testWidgets(
    '2023 continued civil clauses and high-deposit indefinite tenancy render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [44, 45, 47, 58, 66, 71, 72, 78, 79, 80]) {
        final q =
            bank.byId['realtor-34-stage1-A-${n.toString().padLeft(2, '0')}']!;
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
