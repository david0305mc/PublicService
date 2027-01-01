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
  test('2023 realty accepts every official questions15 and27 choice and restores forty practice answers', () async {
    for (final accepted in [0, 1, 2, 3, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2023 && p.subject == 'realtor-realty',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2022 && p.subject == 'realtor-realty',
      );
      expect(paper.questions, hasLength(40));
      expect(bank.byId['realtor-34-stage1-A-29']!.key, [3]);
      expect(paper.questions.singleWhere((q) => q.data['number'] == 27).key, [
        0,
        1,
        2,
        3,
        4,
      ]);
      expect(paper.questions.singleWhere((q) => q.data['number'] == 15).key, [
        0,
        1,
        2,
        3,
        4,
      ]);
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(paper);
      for (var i = 0; i < paper.questions.length; i++) {
        await c.answer(
          paper.questions[i],
          [15, 27].contains(paper.questions[i].data['number'])
              ? accepted
              : paper.questions[i].key.first,
          'sure',
        );
        if (i < paper.questions.length - 1) await c.next();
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
        (p) => p.questions.first.id.startsWith('realtor-34-stage1-A-'),
      );
      expect(mock.expected, 80);
      expect(mock.minutes, 100);
      expect(mock.available, mock.questions.length == 80);
      if (mock.questions.length < 80) {
        expect(mock.questions, hasLength(79));
        await expectLater(restored.startMock(mock), throwsStateError);
        expect(restored.activeMock, isNull);
      }
    }
  });
  testWidgets(
    '2023 demand fraction and continued questions4 and33 render at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [4, 6, 11, 12, 15, 27, 33, 35, 37]) {
        final q = bank.questions.singleWhere(
          (q) => q.id == 'realtor-34-stage1-A-${n.toString().padLeft(2, '0')}',
        );
        if (n == 6) expect(q.body, contains('<math'));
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
  test('2023 first stage restores eighty answers and grades both multiple-answer keys', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-34-stage1-A-'),
    );
    expect(exam.available, true);
    expect(exam.minutes, 100);
    expect(exam.questions, hasLength(80));
    expect(
      exam.questions.take(40).every((q) => q.subject == 'realtor-realty'),
      true,
    );
    expect(
      exam.questions.skip(40).every((q) => q.subject == 'realtor-civil'),
      true,
    );
    expect(exam.questions[28].key, [3]);
    for (final i in [14, 26]) {
      expect(exam.questions[i].key, [0, 1, 2, 3, 4]);
    }
    for (final dual in [3]) {
      for (final all in [0, 1, 2, 3, 4]) {
        final storage = MemoryStorage();
        final c = await StudyController.load(storage, bank);
        await c.configureExam('realtor-stage1', ['realtor-stage1']);
        final broker = c.myPapers.singleWhere(
          (p) => p.year == 2023 && p.subject == 'realtor-realty',
        );
        final public = c.myPapers.singleWhere(
          (p) => p.year == 2023 && p.subject == 'realtor-civil',
        );
        final older = c.myPapers.singleWhere(
          (p) => p.year == 2022 && p.subject == 'realtor-civil',
        );
        for (final p in [broker, public, older]) {
          expect(p.questions, hasLength(40));
          await c.openPaper(p);
          await c.answer(p.first, p.first.key.first, 'sure');
          await c.next();
        }
        await c.setStatusOption(StatusOption.exclude, false);
        await c.startMock(exam);
        for (var i = 0; i < 80; i++) {
          await c.moveMock(i);
          await c.chooseMockAnswer(
            i == 28
                ? dual
                : (i == 14 || i == 26)
                ? all
                : exam.questions[i].key.first,
          );
        }
        await c.pauseMock();
        final reopened = await StudyController.load(storage, bank);
        expect(reopened.activeMock!['answers'], hasLength(80));
        expect(reopened.activeMock!['answers'][exam.questions[28].id], dual);
        expect(reopened.activeMock!['answers'][exam.questions[14].id], all);
        for (final p in [broker, public, older]) {
          expect(reopened.paperCheckpoint(p)!['index'], 1);
        }
        final restored = await StudyController.load(MemoryStorage(), bank);
        await restored.restore(reopened.export());
        expect(
          restored.activeMock!['answers'],
          reopened.activeMock!['answers'],
        );
        await restored.finishMock();
        expect(restored.activeMock, isNull);
        expect(restored.mockHistory.single['score'], 100);
        expect(restored.mockHistory.single['thresholdMet'], true);
        final results = restored.mockHistory.single['results'] as Map;
        expect(results, hasLength(80));
        expect(results.values.every((r) => r['correct'] == true), true);
        expect(restored.attempts, hasLength(83));
        for (final p in [broker, public, older]) {
          expect(restored.paperCheckpoint(p)!['index'], 1);
        }
        final submitted = await StudyController.load(MemoryStorage(), bank);
        await submitted.restore(restored.export());
        expect(submitted.mockHistory.single['score'], 100);
        expect(submitted.attempts, hasLength(83));
        expect(submitted.activeMock, isNull);
        for (final p in [broker, public, older]) {
          expect(submitted.paperCheckpoint(p)!['index'], 1);
        }
      }
    }
  });
}
