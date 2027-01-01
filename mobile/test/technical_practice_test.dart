import 'package:gongbu_mobile/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());

  const plans = {
    'industrial-safety': (120, 180),
    'electrical-engineer': (100, 150),
    'electrical-craftsman': (60, 60),
  };

  for (final entry in plans.entries) {
    final id = entry.key;
    final (count, minutes) = entry.value;
    testWidgets('$id can open an authored paper at 360px', (tester) async {
      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('$id-written', [id]);
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pumpAndSettle();
      final tile = find.text(c.myPapers.first.subjectName).last;
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('공식 최종정답'), findsNothing);
      expect(find.text('큐넷 종목 안내'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '학습 시작'));
      await tester.pumpAndSettle();
      expect(find.textContaining('실제 기출이 아닙니다'), findsWidgets);
      final q = c.sessionQuestions.first;
      await c.answer(q, q.key.single, 'sure');
      await tester.pumpAndSettle();
      expect(find.textContaining('자체 예제 정답'), findsWidgets);
      expect(find.textContaining('공식 최종정답'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
    test('$id backups retain bookmarks, mistakes and checkpoints', () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('$id-written', [id]);
      final paper = c.myPapers.first;
      final q = paper.first;
      await c.openPaper(paper);
      await c.star(q.id);
      await c.answer(q, (q.key.single + 1) % 4, 'unsure');
      await c.next();
      final other = await StudyController.load(MemoryStorage(), bank);
      await other.restore(c.export());
      expect(other.bookmarks, contains(q.id));
      expect(other.paperWrong(paper), 1);
      expect(other.session!['index'], 1);
      expect(other.session!['paperId'], paper.id);
      expect(other.examTrack!['id'], '$id-written');
    });
    test('$id offers only its own samples and resumes a timed paper', () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('$id-written', [id]);
      expect(c.examCategory, ExamCategory.certificate);
      expect(c.myPapers, hasLength(count ~/ 20));
      expect(c.quickPool, hasLength(count));
      for (final p in c.myPapers) {
        expect(p.questions, hasLength(20));
        expect(p.title, contains('자체 연습'));
        for (final q in p.questions) {
          expect(q.official, isFalse);
          expect(q.data['answerSourceUrl'], isNull);
          expect(q.data['programId'], id);
          expect(q.options.toSet(), hasLength(4));
          expect(q.explanation.length, greaterThan(15));
        }
      }
      final exam = c.offeredMocks.first;
      expect(exam.profile, '$id-written');
      expect(exam.questions, hasLength(count));
      expect(exam.available, isTrue);
      await c.startMock(exam);
      await c.chooseMockAnswer(exam.questions.first.key.single);
      await c.pauseMock();
      final restored = await StudyController.load(storage, bank);
      expect(restored.activeMock!['durationMs'], minutes * 60000);
      expect(restored.activeMock!['answers'], hasLength(1));
      await restored.finishMock();
      final done = await StudyController.load(storage, bank);
      expect(done.mockHistory.single['results'], hasLength(count));
      expect(done.mockHistory.single['thresholdMet'], false);
    });
  }

  test('engineering subject minimum and craftsman overall cutoff', () async {
    Future<void> grade(String profile, List<int> correct, bool passes) async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final exam = bank.timedExams.singleWhere(
        (e) => e.profile == '$profile-written',
      );
      await c.startMock(exam);
      await c.change((s) {
        s['mobileMock']['answers'] = <String, dynamic>{
          for (final q in exam.questions)
            if (q.data['number'] <= correct[exam.subjects.indexOf(q.subject)])
              q.id: q.key.single,
        };
      });
      await c.finishMock();
      expect(
        c.mockHistory.single['thresholdMet'],
        passes,
        reason: '$profile $correct',
      );
    }

    await grade('industrial-safety', [7, 20, 20, 20, 20, 20], false);
    await grade('industrial-safety', [8, 12, 12, 12, 12, 16], true);
    await grade('electrical-engineer', [7, 20, 20, 20, 20], false);
    await grade('electrical-engineer', [8, 12, 12, 12, 16], true);
    await grade('electrical-engineer', [11, 12, 12, 12, 12], false);
    await grade('electrical-craftsman', [0, 16, 20], true);
    await grade('electrical-craftsman', [11, 12, 12], false);
  });
}
