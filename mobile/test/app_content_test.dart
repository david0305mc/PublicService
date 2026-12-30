import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;
import 'unsplit_bank.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('2020 broker restores both accepted question8 choices and separates practice years', () async {
    final bank = await QuestionBank.loadAll();
    for (final answer in [2, 3]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2020 && p.subject == 'realtor-broker',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-broker',
      );
      expect(paper.questions, hasLength(40));
      expect(paper.first.id, 'realtor-31-stage2-session1-A-01');
      expect(paper.questions[7].key, [2, 3]);
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(paper);
      for (var i = 0; i < 7; i++) {
        await c.next();
      }
      await c.answer(paper.questions[7], answer, 'sure');
      await c.next();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.paperCheckpoint(paper)!['index'], 8);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      expect(reopened.attempts.last['correct'], true);
      final timed = buildTimedExams(bank).singleWhere(
        (p) =>
            p.questions.first.year == 2020 &&
            p.questions.first.id.startsWith('realtor-31-stage2-session1-A-'),
      );
      expect(timed.questions, hasLength(80));
      expect(timed.expected, 80);
      expect(timed.available, true);
      await reopened.startMock(timed);
      expect(reopened.activeMock, isNotNull);
    }
  });
  test(
    '2020 realty restores its own checkpoint and opens the complete timed exam',
    () async {
      final bank = await QuestionBank.loadAll();
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2020 && p.subject == 'realtor-realty',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-realty',
      );
      expect(paper.questions, hasLength(40));
      expect(paper.first.id, 'realtor-31-stage1-A-01');
      for (final option in bank.byId['realtor-31-stage1-A-30']!.options) {
        expect(option, contains('<math'));
        expect(option, contains('data-tex'));
      }
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(paper);
      await c.answer(paper.first, 4, 'sure');
      await c.next();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.paperCheckpoint(paper)!['index'], 1);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      expect(reopened.attempts.last['correct'], true);
      final timed = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.year == 2020 && p.profile == 'realtor-stage1',
      );
      expect(timed.questions, hasLength(80));
      expect(timed.expected, 80);
      expect(timed.available, true);
      await reopened.startMock(timed);
      expect(reopened.activeMock, isNotNull);
    },
  );
  test('app realtor eighty questions keep fifth-choice grading and saved study across exams', () async {
    final bank = await QuestionBank.loadAll();
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    expect(c.myPapers.where((p) => p.year == 2026).length, 2);
    expect(
      c.myPapers.where((p) => p.year == 2026).map((p) => p.questions.length),
      everyElement(40),
    );
    expect(
      c.myPapers.where((p) => p.year == 2026).expand((p) => p.questions).length,
      80,
    );
    final civil = c.myPapers.firstWhere((p) => p.subject == 'realtor-civil');
    expect(civil.first.data['number'], 41);
    final q = bank.byId['realtor-37-stage1-79']!;
    expect(q.options.length, 5);
    expect(q.key, [4]);
    expect(q.authored['verification']['expertReviewed'], false);
    expect(q.data['solutionHtml'], contains('전문 감수 전'));
    await c.openPaper(civil);
    await c.answer(civil.first, civil.first.key.first, 'sure');
    await c.next();
    await c.configureExam('civil-9', ['local']);
    final reopened = await StudyController.load(storage, bank);
    await reopened.configureExam('realtor-stage1', ['realtor-stage1']);
    expect(reopened.paperCheckpoint(civil)!['index'], 1);
    expect(reopened.attempts.length, 1);
    await reopened.start([q]);
    await reopened.answer(q, 4, 'sure');
    expect(reopened.attempts.last['correct'], true);
    expect(reopened.attempts.last['answer'], 4);
  });
  test('stage2 subjects preserve checkpoints, partial coverage, tables and stage1 records', () async {
    final bank = await QuestionBank.loadAll();
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    expect(c.myPapers.length, 30);
    final historical = c.myPapers.singleWhere(
      (p) => p.year == 2017 && p.subject == 'realtor-broker',
    );
    expect(historical.booklet, 'A');
    expect(historical.partiallyReviewed, false);
    expect(
      historical.questions.map((q) => q.data['number']),
      List.generate(40, (i) => i + 1),
    );
    final historicalPublic = c.myPapers.singleWhere(
      (p) => p.year == 2017 && p.subject == 'realtor-public-law',
    );
    expect(historicalPublic.partiallyReviewed, false);
    expect(
      historicalPublic.questions.map((q) => q.data['number']),
      List.generate(40, (i) => i + 41),
    );
    expect(
      historicalPublic.questions.map((q) => q.data['subjectNumber']),
      List.generate(40, (i) => i + 1),
    );
    await c.openPaper(historicalPublic);
    await c.next();
    await c.openPaper(historical);
    final restoredHistorical = await StudyController.load(storage, bank);
    expect(restoredHistorical.paperCheckpoint(historicalPublic)!['index'], 1);
    expect(restoredHistorical.paperCheckpoint(historical)!['index'], 0);
    final historicalTax = c.myPapers.singleWhere(
      (p) => p.year == 2017 && p.subject == 'realtor-disclosure-tax',
    );
    expect(historicalTax.questions.length, 40);
    expect(historicalTax.partiallyReviewed, false);
    expect(historicalTax.questions[11].key, [0, 1, 2, 3, 4]);
    final paper = c.myPapers.firstWhere(
      (p) => p.year == 2026 && p.subject == 'realtor-broker',
    );
    final publicLaw = c.myPapers.firstWhere(
      (p) => p.year == 2026 && p.subject == 'realtor-public-law',
    );
    expect(
      publicLaw.questions.map((q) => q.data['number']),
      List.generate(40, (i) => i + 41),
    );
    expect(
      publicLaw.questions.map((q) => q.data['subjectNumber']),
      List.generate(40, (i) => i + 1),
    );
    expect(publicLaw.coverageLabel, '40문항 수록');
    final tax = c.myPapers.firstWhere(
      (p) => p.year == 2026 && p.subject == 'realtor-disclosure-tax',
    );
    expect(tax.questions.length, 39);
    expect(tax.partiallyReviewed, true);
    expect(tax.questions.any((q) => q.data['number'] == 24), false);
    final table = bank.byId['realtor-37-stage2-session2-38']!;
    expect(
      (table.authored['content']['prompt'] as List)
          .expand((p) => p as List)
          .any((t) => t['type'] == 'table'),
      true,
    );
    expect(
      paper.questions.map((q) => q.data['number']),
      List.generate(40, (i) => i + 1),
    );
    expect(paper.partiallyReviewed, false);
    expect(paper.coverageLabel, '40문항 수록');
    expect(paper.booklet, '미표기');
    await c.openPaper(paper);
    await c.answer(paper.first, paper.first.key.first, 'sure');
    await c.next();
    await c.openPaper(publicLaw);
    await c.answer(publicLaw.first, 3, 'sure');
    expect(c.attempts.last['correct'], true);
    await c.next();
    await c.openPaper(tax);
    await c.answer(tax.first, tax.first.key.first, 'sure');
    await c.next();
    expect(c.paperCheckpoint(tax)!['index'], 1);
    expect(c.paperCheckpoint(paper)!['index'], 1);
    expect(c.paperCheckpoint(publicLaw)!['index'], 1);
    final q = bank.byId['realtor-37-stage2-session1-06']!;
    await c.start([q]);
    await c.answer(q, 4, 'sure');
    expect(c.attempts.last['correct'], true);
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.attempts.last['questionId'], q.id);
    expect(reopened.paperCheckpoint(paper)!['index'], 1);
    expect(reopened.paperCheckpoint(publicLaw)!['index'], 1);
    expect(reopened.paperCheckpoint(tax)!['index'], 1);
    await reopened.configureExam('realtor-stage1', ['realtor-stage1']);
    expect(
      reopened.myPapers
          .where((p) => p.year == 2026)
          .expand((p) => p.questions)
          .length,
      80,
    );
  });
  test('2018 complete subjects preserve separate checkpoints and unlock the eighty question timed exam', () async {
    final bank = await QuestionBank.loadAll();
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2018 && p.subject == 'realtor-realty',
    );
    expect(paper.questions, hasLength(40));
    expect(paper.booklet, 'A');
    expect(paper.partiallyReviewed, false);
    expect(paper.coverageLabel, '40문항 수록');
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2017 && p.subject == 'realtor-realty',
    );
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(paper);
    expect(paper.first.id, 'realtor-29-stage1-A-01');
    await c.answer(paper.first, 1, 'sure');
    await c.next();
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.paperCheckpoint(paper)!['index'], 1);
    expect(reopened.paperCheckpoint(older)!['index'], 1);
    expect(reopened.attempts.last['questionId'], paper.first.id);
    expect(reopened.attempts.last['correct'], true);
    final timed = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.year == 2018 && p.profile == 'realtor-stage1',
    );
    expect(timed.questions, hasLength(80));
    expect(timed.expected, 80);
    expect(timed.available, true);
    await reopened.startMock(timed);
    expect(reopened.attempts, hasLength(2));
  });
  test('2019 realty saves distinct checkpoints, keeps table cells and opens the complete timed exam', () async {
    final bank = await QuestionBank.loadAll();
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2019 && p.subject == 'realtor-realty',
    );
    expect(paper.questions, hasLength(40));
    expect(paper.booklet, 'A');
    expect(paper.partiallyReviewed, false);
    expect(paper.coverageLabel, '40문항 수록');
    expect(paper.first.id, 'realtor-30-stage1-A-01');
    expect(paper.first.options[1], contains('<table'));
    expect(paper.first.options[1], contains('물리적(기술적) 개념'));
    for (final n in [6, 16, 26, 39]) {
      final q =
          bank.byId['realtor-30-stage1-A-${n.toString().padLeft(2, '0')}']!;
      expect(q.body, contains('<table'));
    }
    expect(bank.byId['realtor-30-stage1-A-39']!.body, contains('일반상업지역'));
    expect(bank.byId['realtor-30-stage1-A-41']!.subject, 'realtor-civil');
    expect(bank.byId['realtor-30-stage1-A-80']!.key, [0, 1, 2, 3, 4]);
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2018 && p.subject == 'realtor-realty',
    );
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(paper);
    await c.answer(paper.first, 1, 'sure');
    await c.next();
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.paperCheckpoint(paper)!['index'], 1);
    expect(reopened.paperCheckpoint(older)!['index'], 1);
    expect(reopened.attempts.last['questionId'], paper.first.id);
    expect(reopened.attempts.last['correct'], true);
    final timed = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.year == 2019 && p.profile == 'realtor-stage1',
    );
    expect(timed.minutes, 100);
    expect(timed.expected, 80);
    expect(timed.questions, hasLength(80));
    expect(timed.available, true);
    await reopened.startMock(timed);
    expect(reopened.activeMock, isNotNull);
    expect(reopened.attempts, hasLength(2));
  });
  test('2019 complete subjects keep practice checkpoints separate and unlock the timed exam', () async {
    final bank = await QuestionBank.loadAll();
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2019 && p.subject == 'realtor-broker',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2018 && p.subject == 'realtor-broker',
    );
    expect(paper.questions, hasLength(40));
    expect(paper.first.id, 'realtor-30-stage2-session1-A-01');
    expect(paper.booklet, 'A');
    expect(paper.partiallyReviewed, false);
    expect(paper.coverageLabel, '40문항 수록');
    expect(
      bank.byId['realtor-30-stage2-session1-A-41']!.subject,
      'realtor-public-law',
    );
    expect(bank.byId['realtor-30-stage2-session1-A-80']!.key, [2]);
    expect(paper.questions[24].options[3], contains('1월 이내'));
    expect(paper.questions[36].options[4], contains('별도로 배당요구'));
    expect(paper.questions[38].options[4], contains('관리처분계약'));
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(paper);
    await c.answer(paper.first, 2, 'sure');
    await c.next();
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.paperCheckpoint(paper)!['index'], 1);
    expect(reopened.paperCheckpoint(older)!['index'], 1);
    expect(reopened.attempts.last['questionId'], paper.first.id);
    expect(reopened.attempts.last['correct'], true);
    final timed = buildTimedExams(bank).singleWhere(
      (p) =>
          p.questions.first.year == 2019 &&
          p.profile == 'realtor-stage2' &&
          p.questions.first.id.startsWith('realtor-30-stage2-session1-A-'),
    );
    expect(timed.minutes, 100);
    expect(timed.expected, 80);
    expect(timed.questions, hasLength(80));
    expect(timed.available, true);
    await reopened.startMock(timed);
    expect(reopened.activeMock, isNotNull);
    expect(reopened.attempts, hasLength(2));
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.paperCheckpoint(paper)!['index'], 1);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    expect(restored.attempts.last['correct'], true);
  });
}
