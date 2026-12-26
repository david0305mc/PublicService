import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('app realtor eighty questions keep fifth-choice grading and saved study across exams', () async {
    final bank = await QuestionBank.load();
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    expect(c.myPapers.length, 2);
    expect(c.myPapers.map((p) => p.questions.length), everyElement(40));
    expect(c.myPapers.expand((p) => p.questions).length, 80);
    final civil = c.myPapers.firstWhere((p) => p.subject == 'realtor-civil');
    expect(civil.first.data['number'], 41);
    final q = bank.byId['realtor-37-stage1-79']!;
    expect(q.options.length, 5);
    expect(q.key, [4]);
    expect(q.data['verification']['expertReviewed'], false);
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
  test(
    'complete broker subject preserves grading and keeps stage1 checkpoints',
    () async {
      final bank = await QuestionBank.load();
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      expect(c.myPapers.length, 1);
      final paper = c.myPapers.single;
      expect(
        paper.questions.map((q) => q.data['number']),
        List.generate(40, (i) => i + 1),
      );
      expect(paper.partiallyReviewed, false);
      expect(paper.coverageLabel, '40문항 수록');
      expect(paper.booklet, '미표기');
      await c.openPaper(paper);
      final q = bank.byId['realtor-37-stage2-session1-06']!;
      await c.start([q]);
      await c.answer(q, 4, 'sure');
      expect(c.attempts.last['correct'], true);
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.attempts.last['questionId'], q.id);
      await reopened.configureExam('realtor-stage1', ['realtor-stage1']);
      expect(reopened.myPapers.expand((p) => p.questions).length, 80);
    },
  );
}
