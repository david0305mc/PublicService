import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;
import 'unsplit_bank.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'first stage five-choice papers restore fifth answer and bookmark',
    () async {
      final bank = await QuestionBank.loadAll();
      final controller = await StudyController.load(MemoryStorage(), bank);
      await controller.configureExam('psat7', ['psat7']);
      final papers = controller.myPapers;
      expect(
        papers.map((p) => p.subject),
        unorderedEquals(['verbal', 'datainterpretation', 'judgment']),
      );
      for (final paper in papers) {
        expect(paper.questions, hasLength(25));
        expect(paper.booklet, '사');
        for (final item in paper.questions) {
          expect(item.options, hasLength(5));
          expect(item.data['choiceNotes'], hasLength(5));
          expect(item.presentation.stem, contains('images/psat7/2026/'));
          expect(item.presentation.choices, isEmpty);
        }
      }
      final paper = papers.singleWhere((p) => p.subject == 'verbal');
      final q = paper.questions[3];
      expect(q.key.single, 4);
      await controller.openPaper(paper);
      for (final item in paper.questions.take(3)) {
        await controller.answer(item, item.key.single, 'sure');
        await controller.next();
      }
      await controller.star(q.id);
      await controller.answer(q, 4, 'sure');
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(controller.export());
      expect(restored.paperCorrect(paper), 4);
      expect(restored.state['bookmarks'], contains(q.id));
      expect(restored.examTrack!['id'], 'psat7');
      await restored.configureExam('psat5', ['psat5']);
      final fifth = restored.myPapers.singleWhere((p) => p.subject == 'verbal');
      expect(
        restored.myPapers.map((p) => p.subject),
        unorderedEquals([
          'constitution',
          'verbal',
          'datainterpretation',
          'judgment',
        ]),
      );
      final constitution = restored.myPapers.singleWhere(
        (p) => p.subject == 'constitution',
      );
      expect(constitution.questions, hasLength(25));
      for (final item in constitution.questions) {
        expect(item.options, hasLength(4));
        expect(item.data['choiceNotes'], hasLength(4));
        expect(item.authored['references'], isNotEmpty);
      }
      expect(fifth.booklet, '나');
      expect(fifth.questions, hasLength(40));
      expect(fifth.questions.first.id, isNot(paper.questions.first.id));
      expect(restored.paperCorrect(fifth), 0);
      await restored.openPaper(fifth);
      await restored.answer(
        fifth.questions.first,
        fifth.questions.first.key.single,
        'sure',
      );
      final copy = await StudyController.load(MemoryStorage(), bank);
      await copy.restore(restored.export());
      expect(copy.examTrack!['id'], 'psat5');
      expect(copy.paperCorrect(fifth), 1);
      expect(copy.paperCorrect(paper), 4);
      expect(copy.state['bookmarks'], contains(q.id));
    },
  );

  test(
    'regional talent restores only selected papers and keeps prior progress',
    () async {
      final bank = await QuestionBank.loadAll();
      final controller = await StudyController.load(MemoryStorage(), bank);
      await controller.configureExam('regional9', ['regional9']);
      final papers = controller.myPapers;
      expect(
        papers.map((p) => (p.year, p.subject)),
        unorderedEquals([
          (2026, 'korean'),
          (2026, 'english'),
          (2026, 'history'),
          (2025, 'english'),
          (2025, 'korean'),
          (2025, 'history'),
          (2024, 'korean'),
          (2024, 'english'),
          (2024, 'history'),
          (2023, 'history'),
          (2023, 'english'),
          (2023, 'korean'),
          (2022, 'history'),
          (2022, 'english'),
          (2022, 'korean'),
          (2021, 'korean'),
          (2021, 'english'),
          (2021, 'history'),
          (2020, 'korean'),
          (2020, 'english'),
          (2020, 'history'),
        ]),
      );
      for (final p in papers) {
        expect(p.source, 'regional9');
        expect(p.questions, hasLength(20));
        expect(p.booklet, {2024, 2022, 2020}.contains(p.year) ? '나' : '가');
        for (final q in p.questions) {
          expect(q.options, hasLength(4));
          expect(q.data['choiceNotes'], hasLength(4));
        }
      }
      final paper = papers.singleWhere(
        (p) => p.subject == 'korean' && p.year == 2026,
      );
      final prior = papers.singleWhere(
        (p) => p.subject == 'history' && p.year == 2025,
      );
      await controller.openPaper(prior);
      final previous = prior.questions.first;
      await controller.answer(previous, previous.key.single, 'sure');
      await controller.openPaper(paper);
      final q = paper.questions.first;
      await controller.answer(q, q.key.single, 'sure');
      await controller.star(q.id);
      final copy = await StudyController.load(MemoryStorage(), bank);
      await copy.restore(controller.export());
      expect(copy.examTrack!['id'], 'regional9');
      expect(copy.paperCorrect(prior), 1);
      expect(copy.paperCorrect(paper), 1);
      expect(copy.state['bookmarks'], contains(q.id));
    },
  );
}
