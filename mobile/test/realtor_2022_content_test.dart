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
  test('2022 realty accepts every official question10 choice and restores forty practice answers', () async {
    for (final accepted in [0, 1, 2, 3, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2022 && p.subject == 'realtor-realty',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2021 && p.subject == 'realtor-realty',
      );
      expect(paper.questions, hasLength(40));
      expect(paper.questions[9].key, [0, 1, 2, 3, 4]);
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(paper);
      for (var i = 0; i < 40; i++) {
        await c.answer(
          paper.questions[i],
          i == 9 ? accepted : paper.questions[i].key.first,
          'sure',
        );
        if (i < 39) await c.next();
      }
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.attempts, hasLength(41));
      expect(reopened.attempts.every((a) => a['correct'] == true), true);
      expect(reopened.paperCheckpoint(paper)!['index'], 39);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(reopened.export());
      expect(restored.attempts, hasLength(41));
      expect(restored.paperCheckpoint(paper)!['index'], 39);
      expect(restored.paperCheckpoint(older)!['index'], 1);
      final mock = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.id.startsWith('realtor-33-stage1-A-'),
      );
      expect(mock.expected, 80);
      expect(mock.minutes, 100);
      expect(mock.available, mock.questions.length == 80);
      if (mock.questions.length < 80) {
        expect(mock.questions, hasLength(40));
        await expectLater(restored.startMock(mock), throwsStateError);
        expect(restored.activeMock, isNull);
      }
    }
  });
  testWidgets(
    '2022 demand fraction and continued question24 render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [8, 10, 12, 20, 24, 29, 39]) {
        final q = bank.questions.singleWhere(
          (q) => q.id == 'realtor-33-stage1-A-${n.toString().padLeft(2, '0')}',
        );
        if (n == 8) expect(q.body, contains('<math'));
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
