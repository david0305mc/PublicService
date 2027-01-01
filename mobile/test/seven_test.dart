import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('customs track keeps saved international law work', () async {
    final controller = await StudyController.load(MemoryStorage(), bank);
    await controller.configureExam('foreign-7', ['national7']);
    final paper = controller.myPapers.singleWhere(
      (p) => p.year == 2026 && p.subject == 'internationalfull',
    );
    await controller.openPaper(paper);
    final q = paper.questions.first;
    await controller.star(q.id);
    await controller.answer(q, q.key.single, 'sure');
    await controller.configureExam('customs-7', ['national7']);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(controller.export());
    expect(restored.examTrack!['subjectIds'], [
      'constitution',
      'publiclaw',
      'customsfull',
      'trade',
    ]);
    expect(restored.state['bookmarks'], contains(q.id));
    expect(restored.paperCorrect(paper), 1);
  });
  test('correction track keeps saved criminal law work', () async {
    final controller = await StudyController.load(MemoryStorage(), bank);
    await controller.configureExam('prosecution-7', ['national7']);
    final paper = controller.myPapers.singleWhere(
      (p) => p.year == 2026 && p.subject == 'criminal',
    );
    await controller.openPaper(paper);
    final q = paper.questions.first;
    await controller.star(q.id);
    await controller.answer(q, q.key.single, 'sure');
    await controller.configureExam('correction-7', ['national7']);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(controller.export());
    expect(restored.examTrack!['subjectIds'], [
      'constitution',
      'correctionfull',
      'procedure',
      'publiclaw',
    ]);
    expect(restored.state['bookmarks'], contains(q.id));
    expect(restored.paperCorrect(paper), 1);
  });
  for (final (subject, track) in [
    ('regional', 'local7'),
    ('chemintro', 'chemical-local7'),
    ('chemintro', 'environment-local7'),
    ('developmentlocal', 'developmentlocal-local7'),
    ('biointro', 'agriculture-local7'),
    ('biointro', 'forestry-local7'),
    ('labor', 'labor-local7'),
    ('economics', 'economics-local7'),
    ('korean', 'local7'),
    ('constitution', 'local7'),
    ('publiclaw', 'local7'),
    ('publicadmin', 'local7'),
    ('physics', 'electric-local7'),
  ]) {
    test('local7 $track $subject paper keeps A booklet and progress', () async {
      final controller = await StudyController.load(MemoryStorage(), bank);
      await controller.configureExam(track, ['local7']);
      final paper = controller.myPapers.singleWhere(
        (p) => p.year == 2026 && p.subject == subject,
      );
      expect(paper.coverTitle, '지방직\n7급');
      expect(paper.booklet, 'A');
      expect(paper.questions, hasLength(20));
      expect(paper.questions.first.id, 'official-2026-local7-$subject-01');
      await controller.openPaper(paper);
      await controller.star(paper.questions.first.id);
      final first = paper.questions.first;
      await controller.answer(first, first.key.single, 'sure');
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(controller.export());
      expect(restored.paperCorrect(paper), 1);
      expect(restored.state['bookmarks'], contains(paper.questions.first.id));
    });
  }
  for (final (subject, track) in [
    ('circuits', 'electric-7'),
    ('penology', 'protection-7'),
    ('procedure', 'prosecution-7'),
    ('criminal', 'prosecution-7'),
    ('publicadmin', 'admin-7'),
    ('publiclaw', 'admin-7'),
    ('publiclaw', 'correction-7'),
    ('personnel', 'personnel-7'),
    ('psychology', 'protection-7'),
    ('pedagogy', 'education-7'),
    ('election', 'election-7'),
    ('disasterlaw', 'disaster-7'),
    ('urban', 'disaster-7'),
    ('safety', 'disaster-7'),
    ('disaster', 'disaster-7'),
    ('landscape', 'forestry-7'),
    ('forestry', 'forestry-7'),
    ('silviculture', 'forestry-7'),
    ('soilscience', 'agriculture-7'),
    ('foodcrops', 'agriculture-7'),
    ('cultivation', 'agriculture-7'),
    ('biointro', 'agriculture-7'),
    ('ecology', 'environment-7'),
    ('envplan', 'environment-7'),
    ('enveng', 'environment-7'),
    ('reactions', 'chemical-7'),
    ('transport', 'chemical-7'),
    ('chemthermo', 'chemical-7'),
    ('chemintro', 'chemical-7'),
    ('soilmechanics', 'civilengineering-7'),
    ('hydraulics', 'civilengineering-7'),
    ('mechanicsfull', 'civilengineering-7'),
    ('archwork', 'architecture-7'),
    ('archstructure', 'architecture-7'),
    ('archplan', 'architecture-7'),
    ('artificialintelligence', 'data-7'),
    ('algorithms', 'data-7'),
    ('security', 'development-7'),
    ('software', 'development-7'),
    ('database', 'development-7'),
    ('structures', 'development-7'),
    ('electroniccircuits', 'transmission-7'),
    ('communications', 'transmission-7'),
    ('control', 'mechanical-7'),
    ('design', 'mechanical-7'),
    ('machining', 'mechanical-7'),
    ('machines', 'electric-7'),
    ('electromagnetism', 'electric-7'),
    ('physics', 'electric-7'),
    ('correctionfull', 'correction-7'),
    ('trade', 'customs-7'),
    ('customsfull', 'customs-7'),
    ('taxfull', 'tax-7'),
    ('accounting', 'audit-7'),
    ('accounting', 'finance-7'),
    ('accounting', 'tax-7'),
    ('civilprocedure', 'legal-7'),
    ('civillaw', 'legal-7'),
    ('politics', 'foreign-7'),
    ('internationalfull', 'foreign-7'),
    ('statistics', 'statistics-7'),
    ('business', 'audit-7'),
    ('labor', 'labor-7'),
    ('economics', 'admin-7'),
    ('constitution', 'admin-7'),
  ]) {
    test(
      'national7 2026 $track $subject preserves answers and bookmarks',
      () async {
        final controller = await StudyController.load(MemoryStorage(), bank);
        await controller.configureExam(track, ['national7']);
        final paper = controller.myPapers.singleWhere(
          (p) => p.year == 2026 && p.subject == subject,
        );
        expect(paper.coverTitle, '국가직\n7급');
        expect(paper.booklet, '나');
        const count = 25;
        expect(paper.questions, hasLength(count));
        if (subject == 'publiclaw') {
          expect(paper.questions[1].id, 'official-2026-national7-publiclaw-02');
          expect(paper.questions[2].id, 'official-2026-national7-publiclaw-03');
        }
        if (subject == 'silviculture') {
          expect(paper.questions[22].id, 'official-2026-national7-silviculture-23');
          expect(paper.questions[23].id, 'official-2026-national7-silviculture-24');
          expect(paper.questions[23].key.single, 0);
          expect(paper.questions[24].id, 'official-2026-national7-silviculture-25');
        }
        if (subject == 'hydraulics') {
          expect(paper.questions[20].pendingExplanation,isTrue); expect(paper.questions[20].id,'official-2026-national7-hydraulics-21'); expect(paper.questions[21].id, 'official-2026-national7-hydraulics-22');
        }
        expect(paper.questions.last.id, 'official-2026-national7-$subject-25');
        await controller.openPaper(paper);
        await controller.star(paper.questions.last.id);
        for (final q in paper.questions) {
          await controller.answer(q, q.key.single, 'sure');
          if (q != paper.questions.last) await controller.next();
        }
        final restored = await StudyController.load(MemoryStorage(), bank);
        await restored.restore(controller.export());
        expect(restored.paperCorrect(paper), count);
        expect(restored.paperCheckpoint(paper)!['index'], count - 1);
        expect(restored.state['bookmarks'], contains(paper.questions.last.id));
      },
    );
  }
}
