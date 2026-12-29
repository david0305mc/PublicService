import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'first stage five-choice papers restore fifth answer and bookmark',
    () async {
      final bank = await QuestionBank.load();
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
    },
  );
}
