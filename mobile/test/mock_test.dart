import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late TimedExam paper;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
    paper = buildTimedExams(bank)
        .firstWhere((p) => p.profile == 'realtor-stage1' && p.available);
  });

  test('2020 second session restores forty answers and accepts all question29 choices', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) =>
          p.questions.first.year == 2020 &&
          p.questions.first.id.startsWith('realtor-31-stage2-session2-A-'),
    );
    expect(exam.available, true);
    expect(exam.minutes, 50);
    expect(exam.expected, 40);
    expect(exam.questions, hasLength(40));
    expect(exam.questions[28].key, [0, 1, 2, 3, 4]);
    expect(exam.questions[37].options[3], contains('논ㆍ밭'));
    for (final alternative in [0, 1, 2, 3, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2020 && p.subject == 'realtor-disclosure-tax',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-disclosure-tax',
      );
      final broker = c.myPapers.singleWhere(
        (p) => p.year == 2020 && p.subject == 'realtor-broker',
      );
      for (final p in [current, older, broker]) {
        await c.openPaper(p);
        await c.answer(p.first, p.first.key.first, 'sure');
        await c.next();
      }
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      for (var i = 0; i < 40; i++) {
        await c.moveMock(i);
        await c.chooseMockAnswer(
          i == 28 ? alternative : exam.questions[i].key.first,
        );
      }
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'].length, 40);
      expect(
        reopened.activeMock!['answers'][exam.questions[28].id],
        alternative,
      );
      expect(reopened.activeMock!['answers'][exam.questions.last.id], 4);
      await reopened.finishMock();
      expect(reopened.mockHistory.single['score'], 100);
      expect(
        reopened.mockHistory.single['results'][exam
            .questions[28]
            .id]['correct'],
        true,
      );
      expect(reopened.attempts, hasLength(43));
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(reopened.export());
      expect(restored.mockHistory, hasLength(1));
      for (final p in [current, older, broker]) {
        expect(restored.paperCheckpoint(p)!['index'], 1);
      }
    }
  });

  test('2019 second session restores forty answers and accepts all question35 choices', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) =>
          p.questions.first.year == 2019 &&
          p.questions.first.id.startsWith('realtor-30-stage2-session2-A-'),
    );
    expect(exam.available, true);
    expect(exam.minutes, 50);
    expect(exam.expected, 40);
    expect(exam.questions, hasLength(40));
    expect(exam.questions[34].key, [0, 1, 2, 3, 4]);
    expect(exam.questions[37].options[0], contains('農道'));
    for (final alternative in [0, 1, 2, 3, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-disclosure-tax',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2018 && p.subject == 'realtor-disclosure-tax',
      );
      final broker = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-broker',
      );
      for (final p in [current, older, broker]) {
        await c.openPaper(p);
        await c.answer(p.first, p.first.key.first, 'sure');
        await c.next();
      }
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      for (var i = 0; i < 40; i++) {
        await c.moveMock(i);
        await c.chooseMockAnswer(
          i == 34 ? alternative : exam.questions[i].key.first,
        );
      }
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'].length, 40);
      expect(
        reopened.activeMock!['answers'][exam.questions[34].id],
        alternative,
      );
      expect(reopened.activeMock!['answers'][exam.questions.last.id], 0);
      await reopened.finishMock();
      expect(reopened.mockHistory.single['score'], 100);
      expect(
        reopened.mockHistory.single['results'][exam
            .questions[34]
            .id]['correct'],
        true,
      );
      expect(reopened.attempts, hasLength(43));
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(reopened.export());
      expect(restored.mockHistory, hasLength(1));
      for (final p in [current, older, broker]) {
        expect(restored.paperCheckpoint(p)!['index'], 1);
      }
    }
  });

  test('2019 stage2 restores eighty answers and preserves both practice checkpoints', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) =>
          p.questions.first.year == 2019 &&
          p.profile == 'realtor-stage2' &&
          p.questions.first.id.startsWith('realtor-30-stage2-session1-A-'),
    );
    expect(exam.available, true);
    expect(exam.minutes, 100);
    expect(exam.questions, hasLength(80));
    expect(
      exam.questions.take(40).every((q) => q.subject == 'realtor-broker'),
      true,
    );
    expect(
      exam.questions.skip(40).every((q) => q.subject == 'realtor-public-law'),
      true,
    );
    expect(exam.questions[40].key, [2]);
    expect(exam.questions.last.key, [2]);
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final practice = ['realtor-broker', 'realtor-public-law']
        .map(
          (subject) => c.myPapers.singleWhere(
            (p) => p.year == 2019 && p.subject == subject,
          ),
        )
        .toList();
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2018 && p.subject == 'realtor-public-law',
    );
    for (final p in [...practice, older]) {
      await c.openPaper(p);
      await c.answer(p.first, p.first.key.first, 'sure');
      await c.next();
    }
    await c.setStatusOption(StatusOption.exclude, false);
    await c.startMock(exam);
    for (var i = 0; i < 80; i++) {
      await c.moveMock(i);
      await c.chooseMockAnswer(exam.questions[i].key.first);
    }
    await c.pauseMock();
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.activeMock!['answers'].length, 80);
    expect(reopened.activeMock!['answers'][exam.questions[40].id], 2);
    expect(reopened.activeMock!['answers'][exam.questions.last.id], 2);
    for (final p in [...practice, older]) {
      expect(reopened.paperCheckpoint(p)!['index'], 1);
    }
    await reopened.finishMock();
    expect(reopened.mockHistory.single['score'], 100);
    expect(reopened.mockHistory.single['thresholdMet'], true);
    expect(reopened.mockHistory.single['results'].length, 80);
    expect(reopened.attempts, hasLength(83));
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.mockHistory, hasLength(1));
    for (final p in [...practice, older]) {
      expect(restored.paperCheckpoint(p)!['index'], 1);
    }
  });

  test(
    '2020 first session restores broker-public and both question8 answers',
    () async {
      final exam = buildTimedExams(bank).singleWhere(
        (p) =>
            p.questions.first.year == 2020 &&
            p.profile == 'realtor-stage2' &&
            p.questions.first.id.startsWith('realtor-31-stage2-session1-A-'),
      );
      expect(exam.available, true);
      expect(exam.minutes, 100);
      expect(exam.questions, hasLength(80));
      expect(
        exam.questions.take(40).every((q) => q.subject == 'realtor-broker'),
        true,
      );
      expect(
        exam.questions.skip(40).every((q) => q.subject == 'realtor-public-law'),
        true,
      );
      expect(exam.questions[7].key, [2, 3]);
      for (final answer in [2, 3]) {
        final storage = MemoryStorage();
        final c = await StudyController.load(storage, bank);
        await c.configureExam('realtor-stage2', ['realtor-stage2']);
        final current = c.myPapers.singleWhere(
          (p) => p.year == 2020 && p.subject == 'realtor-public-law',
        );
        final older = c.myPapers.singleWhere(
          (p) => p.year == 2019 && p.subject == 'realtor-public-law',
        );
        await c.openPaper(older);
        await c.answer(older.first, older.first.key.first, 'sure');
        await c.next();
        await c.openPaper(current);
        await c.answer(current.first, current.first.key.first, 'sure');
        await c.next();
        await c.setStatusOption(StatusOption.exclude, false);
        await c.startMock(exam);
        await c.chooseMockAnswer(exam.questions.first.key.first);
        await c.moveMock(40);
        await c.chooseMockAnswer(exam.questions[40].key.first);
        await c.moveMock(7);
        await c.chooseMockAnswer(answer);
        await c.pauseMock();
        final reopened = await StudyController.load(storage, bank);
        expect(reopened.activeMock!['answers'][exam.questions[7].id], answer);
        expect(
          reopened.activeMock!['answers'][exam.questions[40].id],
          exam.questions[40].key.first,
        );
        expect(
          reopened.activeMock!['answers'][exam.questions.first.id],
          exam.questions.first.key.first,
        );
        expect(reopened.paperCheckpoint(current)!['index'], 1);
        expect(reopened.paperCheckpoint(older)!['index'], 1);
        await reopened.finishMock();
        final result = reopened.mockHistory.single['results'];
        for (final q in [
          exam.questions.first,
          exam.questions[40],
          exam.questions[7],
        ]) {
          expect(result[q.id]['correct'], true);
        }
        expect(
          reopened.attempts.where(
            (a) => a['questionId'].toString().startsWith(
              'realtor-31-stage2-session1-A-',
            ),
          ),
          hasLength(81),
        );
        expect(reopened.attempts.first['questionId'], older.first.id);
        expect(
          parseState(reopened.export())['mobileMockHistory'],
          hasLength(1),
        );
      }
    },
  );

  test('2020 A restores both subjects and accepts both official question79 answers', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.year == 2020 && p.profile == 'realtor-stage1',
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
    expect(exam.questions[78].key, [1, 3]);
    for (final answer in [1, 3]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2020 && p.subject == 'realtor-civil',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-civil',
      );
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(current);
      await c.answer(current.first, current.first.key.first, 'sure');
      await c.next();
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      await c.chooseMockAnswer(exam.questions.first.key.first);
      await c.moveMock(40);
      await c.chooseMockAnswer(exam.questions[40].key.first);
      await c.moveMock(78);
      await c.chooseMockAnswer(answer);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][exam.questions[78].id], answer);
      expect(
        reopened.activeMock!['answers'][exam.questions[40].id],
        exam.questions[40].key.first,
      );
      expect(
        reopened.activeMock!['answers'][exam.questions.first.id],
        exam.questions.first.key.first,
      );
      expect(reopened.paperCheckpoint(current)!['index'], 1);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      await reopened.finishMock();
      final result = reopened.mockHistory.single['results'];
      for (final q in [
        exam.questions.first,
        exam.questions[40],
        exam.questions[78],
      ]) {
        expect(result[q.id]['correct'], true);
      }
      expect(
        reopened.attempts.where(
          (a) => a['questionId'].toString().startsWith('realtor-31-stage1-A-'),
        ),
        hasLength(81),
      );
      expect(reopened.attempts.first['questionId'], older.first.id);
      expect(parseState(reopened.export())['mobileMockHistory'], hasLength(1));
    }
  });

  test('2019 A restores both subjects, preserves older checkpoints and accepts every question80 choice', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.year == 2019 && p.profile == 'realtor-stage1',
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
    expect(exam.questions.last.key, [0, 1, 2, 3, 4]);
    for (final answer in [0, 1, 2, 3, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage1', ['realtor-stage1']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2019 && p.subject == 'realtor-civil',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2018 && p.subject == 'realtor-civil',
      );
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(current);
      await c.answer(current.first, current.first.key.first, 'sure');
      await c.next();
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      await c.chooseMockAnswer(exam.questions.first.key.first);
      await c.moveMock(40);
      await c.chooseMockAnswer(exam.questions[40].key.first);
      await c.moveMock(79);
      await c.chooseMockAnswer(answer);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][exam.questions.last.id], answer);
      expect(
        reopened.activeMock!['answers'][exam.questions[40].id],
        exam.questions[40].key.first,
      );
      expect(
        reopened.activeMock!['answers'][exam.questions.first.id],
        exam.questions.first.key.first,
      );
      expect(reopened.paperCheckpoint(current)!['index'], 1);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      await reopened.finishMock();
      final result = reopened.mockHistory.single['results'];
      for (final q in [
        exam.questions.first,
        exam.questions[40],
        exam.questions.last,
      ]) {
        expect(result[q.id]['correct'], true);
      }
      expect(
        reopened.attempts.where(
          (a) => a['questionId'].toString().startsWith('realtor-30-stage1-A-'),
        ),
        hasLength(81),
      );
      expect(reopened.attempts.first['questionId'], older.first.id);
      expect(parseState(reopened.export())['mobileMockHistory'], hasLength(1));
    }
  });

  test(
    'complete 2018 A paper restores both subjects and grades eighty answers',
    () async {
      final exam = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.year == 2018 && p.profile == 'realtor-stage1',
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
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      final realty = exam.questions.first;
      await c.chooseMockAnswer(realty.key.first);
      await c.moveMock(40);
      final civil = exam.questions[40];
      expect(civil.id, 'realtor-29-stage1-A-41');
      await c.chooseMockAnswer(3);
      await c.moveMock(79);
      final last = exam.questions.last;
      await c.chooseMockAnswer(0);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][realty.id], realty.key.first);
      expect(reopened.activeMock!['answers'][civil.id], 3);
      expect(reopened.activeMock!['answers'][last.id], 0);
      expect(reopened.attempts, isEmpty);
      await reopened.finishMock();
      final result = reopened.mockHistory.single['results'];
      expect(result[realty.id]['correct'], true);
      expect(result[civil.id]['correct'], true);
      expect(result[last.id]['correct'], true);
      expect(reopened.attempts, hasLength(80));
      expect(
        reopened.attempts.every(
          (a) => a['questionId'].toString().startsWith('realtor-29-stage1-A-'),
        ),
        true,
      );
    },
  );

  test('2018 second session restores forty answers, accepts both question28 choices and preserves older checkpoints', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) =>
          p.profile == 'realtor-stage2' &&
          p.questions.first.year == 2018 &&
          p.expected == 40,
    );
    expect(exam.available, true);
    expect(exam.minutes, 50);
    expect(exam.questions, hasLength(40));
    expect(
      exam.questions.every((q) => q.subject == 'realtor-disclosure-tax'),
      true,
    );
    expect(exam.questions[27].key, [2, 4]);
    for (final answer in [2, 4]) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage2', ['realtor-stage2']);
      final current = c.myPapers.singleWhere(
        (p) => p.year == 2018 && p.subject == 'realtor-disclosure-tax',
      );
      final older = c.myPapers.singleWhere(
        (p) => p.year == 2017 && p.subject == 'realtor-disclosure-tax',
      );
      expect(current.partiallyReviewed, false);
      expect(current.coverageLabel, '40문항 수록');
      await c.openPaper(older);
      await c.answer(older.first, older.first.key.first, 'sure');
      await c.next();
      await c.openPaper(current);
      await c.answer(current.first, 0, 'sure');
      await c.next();
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      await c.chooseMockAnswer(0);
      await c.moveMock(27);
      await c.chooseMockAnswer(answer);
      await c.moveMock(39);
      await c.chooseMockAnswer(1);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][exam.questions[27].id], answer);
      expect(reopened.paperCheckpoint(older)!['index'], 1);
      expect(reopened.paperCheckpoint(current)!['index'], 1);
      await reopened.finishMock();
      final results = reopened.mockHistory.single['results'];
      expect(results[exam.questions.first.id]['correct'], true);
      expect(results[exam.questions[27].id]['correct'], true);
      expect(results[exam.questions.last.id]['correct'], true);
      expect(
        reopened.attempts.where(
          (a) => a['questionId'].toString().startsWith(
            'realtor-29-stage2-session2-A-',
          ),
        ),
        hasLength(41),
      );
      expect(reopened.attempts.first['questionId'], older.first.id);
    }
  });

  test('2018 stage2 subjects keep independent practice checkpoints', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) =>
          p.profile == 'realtor-stage2' &&
          p.questions.first.year == 2018 &&
          p.expected == 80,
    );
    expect(exam.available, true);
    expect(exam.questions, hasLength(80));
    expect(exam.minutes, 100);
    expect(
      exam.questions.take(40).every((q) => q.subject == 'realtor-broker'),
      true,
    );
    expect(
      exam.questions.skip(40).every((q) => q.subject == 'realtor-public-law'),
      true,
    );
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final paper = c.myPapers.singleWhere(
      (p) => p.year == 2018 && p.subject == 'realtor-broker',
    );
    expect(paper.booklet, 'A');
    expect(paper.partiallyReviewed, false);
    expect(paper.coverageLabel, '40문항 수록');
    expect(paper.first.id, 'realtor-29-stage2-session1-A-01');
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2017 && p.subject == 'realtor-broker',
    );
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(paper);
    await c.answer(paper.first, 0, 'sure');
    await c.next();
    final publicLaw = c.myPapers.singleWhere(
      (p) => p.year == 2018 && p.subject == 'realtor-public-law',
    );
    expect(publicLaw.questions, hasLength(40));
    expect(publicLaw.partiallyReviewed, false);
    expect(publicLaw.first.id, 'realtor-29-stage2-session1-A-41');
    expect(publicLaw.questions[11].key, [0, 1, 2, 3, 4]);
    await c.openPaper(publicLaw);
    await c.answer(publicLaw.first, 4, 'sure');
    await c.next();
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.paperCheckpoint(paper)!['index'], 1);
    expect(reopened.paperCheckpoint(older)!['index'], 1);
    expect(reopened.paperCheckpoint(publicLaw)!['index'], 1);
    expect(reopened.attempts.last['questionId'], publicLaw.first.id);
    expect(reopened.attempts.last['correct'], true);
  });

  test('2018 stage2 eighty-answer timed exam restores and accepts every official answer for question52', () async {
    final exam = buildTimedExams(bank).singleWhere(
      (p) =>
          p.profile == 'realtor-stage2' &&
          p.questions.first.year == 2018 &&
          p.expected == 80,
    );
    expect(exam.available, true);
    expect(exam.expected, 80);
    expect(exam.minutes, 100);
    final allAnswer = exam.questions[51];
    expect(allAnswer.id, 'realtor-29-stage2-session1-A-52');
    expect(allAnswer.key, [0, 1, 2, 3, 4]);
    for (var answer = 0; answer < 5; answer++) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      await c.chooseMockAnswer(0);
      await c.moveMock(40);
      await c.chooseMockAnswer(4);
      await c.moveMock(51);
      await c.chooseMockAnswer(answer);
      await c.moveMock(79);
      await c.chooseMockAnswer(0);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][allAnswer.id], answer);
      expect(reopened.activeMock!['answers'][exam.questions.first.id], 0);
      expect(reopened.activeMock!['answers'][exam.questions[40].id], 4);
      await reopened.finishMock();
      final result = reopened.mockHistory.single['results'];
      expect(result[allAnswer.id]['correct'], true);
      expect(result[exam.questions.first.id]['correct'], true);
      expect(result[exam.questions[40].id]['correct'], true);
      expect(result[exam.questions.last.id]['correct'], true);
      expect(reopened.attempts, hasLength(80));
      expect(
        reopened.attempts.every(
          (a) => a['questionId'].toString().startsWith(
            'realtor-29-stage2-session1-A-',
          ),
        ),
        true,
      );
    }
  });

  test('official sessions require complete distinct originals and preserve timings', () {
    final exams = buildTimedExams(bank);
    expect(paper.questions.length, 80);
    expect(paper.minutes, 100);
    final first = exams.firstWhere(
      (p) => p.profile == 'realtor-stage2' && p.questions.length == 80,
    );
    expect(first.available, true);
    expect(first.minutes, 100);
    final second = exams.firstWhere(
      (p) => p.profile == 'realtor-stage2' && p.questions.length == 40,
    );
    expect(second.available, true);
    expect(second.minutes, 50);
    final missing = TimedExam(
      id: second.id,
      title: second.title,
      profile: second.profile,
      minutes: 50,
      expected: 40,
      subjects: second.subjects,
      questions: second.questions.take(39).toList(),
    );
    expect(missing.available, false);
    final duplicate = TimedExam(
      id: paper.id,
      title: paper.title,
      profile: paper.profile,
      minutes: 100,
      expected: 80,
      subjects: paper.subjects,
      questions: [...paper.questions.take(79), paper.questions.first],
    );
    expect(duplicate.available, false);
  });
  test(
    '2017 A civil additions unlock a separate eighty question timed paper',
    () async {
      final historical = buildTimedExams(bank).singleWhere(
        (p) => p.questions.first.year == 2017 && p.profile == 'realtor-stage1',
      );
      expect(historical.available, true);
      expect(historical.minutes, 100);
      expect(historical.questions.length, 80);
      expect(historical.questions.every((q) => q.data['booklet'] == 'A'), true);
      expect(
        historical.questions.where((q) => q.subject == 'realtor-civil').length,
        40,
      );
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(historical);
      await c.moveMock(40);
      final civil = historical.questions[40];
      expect(civil.id, 'realtor-28-stage1-A-41');
      await c.chooseMockAnswer(civil.key.first);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][civil.id], civil.key.first);
      expect(reopened.attempts, isEmpty);
      await reopened.finishMock();
      expect(reopened.mockHistory.single['results'][civil.id]['correct'], true);
      expect(reopened.attempts.length, 80);
      expect(
        reopened.attempts.every(
          (a) => a['questionId'].toString().startsWith('realtor-28-stage1-A-'),
        ),
        true,
      );
    },
  );
  test('complete 2017 stage2 session1 unlocks eighty questions and restores both subject answers', () async {
    final historical = buildTimedExams(bank).singleWhere(
      (p) =>
          p.questions.first.year == 2017 &&
          p.profile == 'realtor-stage2' &&
          p.questions.first.subject == 'realtor-broker',
    );
    expect(historical.available, true);
    expect(historical.minutes, 100);
    expect(historical.questions.length, 80);
    expect(
      historical.questions.take(40).every((q) => q.subject == 'realtor-broker'),
      true,
    );
    expect(
      historical.questions
          .skip(40)
          .every((q) => q.subject == 'realtor-public-law'),
      true,
    );
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.setStatusOption(StatusOption.exclude, false);
    await c.startMock(historical);
    final broker = historical.questions.first;
    await c.chooseMockAnswer(broker.key.first);
    await c.moveMock(40);
    final publicLaw = historical.questions[40];
    expect(publicLaw.id, 'realtor-28-stage2-session1-A-41');
    await c.chooseMockAnswer(publicLaw.key.first);
    await c.pauseMock();
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.activeMock!['answers'][broker.id], broker.key.first);
    expect(reopened.activeMock!['answers'][publicLaw.id], publicLaw.key.first);
    expect(reopened.attempts, isEmpty);
    await reopened.finishMock();
    final results = reopened.mockHistory.single['results'];
    expect(results[broker.id]['correct'], true);
    expect(results[publicLaw.id]['correct'], true);
    expect(reopened.attempts, hasLength(80));
    expect(
      reopened.attempts.every(
        (a) => a['questionId'].toString().startsWith(
          'realtor-28-stage2-session1-A-',
        ),
      ),
      true,
    );
  });
  test(
    'real 2017 all-answer ruling accepts each of the five choices',
    () async {
      final q = bank.byId['realtor-28-stage2-session2-A-12']!;
      expect(q.key, [0, 1, 2, 3, 4]);
      final c = await StudyController.load(MemoryStorage(), bank);
      for (final choice in q.key) {
        await c.start([q]);
        await c.answer(q, choice, 'sure');
        expect(c.attempts.last['correct'], true);
      }
      expect(c.attempts, hasLength(5));
    },
  );
  test(
    'complete 2017 session2 restores and grades its forty question timed exam',
    () async {
      final exam = buildTimedExams(bank).singleWhere(
        (p) =>
            p.questions.first.year == 2017 &&
            p.questions.first.subject == 'realtor-disclosure-tax',
      );
      expect(exam.available, true);
      expect(exam.questions.length, 40);
      expect(exam.minutes, 50);
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(exam);
      await c.moveMock(11);
      final allAnswers = exam.questions[11];
      expect(allAnswers.id, 'realtor-28-stage2-session2-A-12');
      await c.chooseMockAnswer(4);
      await c.moveMock(29);
      final calculation = exam.questions[29];
      await c.chooseMockAnswer(2);
      await c.pauseMock();
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock!['answers'][allAnswers.id], 4);
      expect(reopened.activeMock!['answers'][calculation.id], 2);
      expect(reopened.attempts, isEmpty);
      await reopened.finishMock();
      final results = reopened.mockHistory.single['results'];
      expect(results[allAnswers.id]['correct'], true);
      expect(results[calculation.id]['correct'], true);
      expect(reopened.attempts, hasLength(40));
      expect(
        reopened.attempts.every(
          (a) => a['questionId'].toString().startsWith(
            'realtor-28-stage2-session2-A-',
          ),
        ),
        true,
      );
    },
  );
  test('editable draft, navigation, flags and paused time persist without grading practice', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final now = DateTime.now();
    await c.start([paper.questions.first]);
    await c.startMock(paper, now: now);
    await c.chooseMockAnswer(0, now: now);
    await c.chooseMockAnswer(2, now: now);
    await c.flagMock();
    await c.moveMock(7);
    await c.pauseMock(now: now.add(const Duration(minutes: 3)));
    expect(c.attempts, isEmpty);
    expect(c.progress, isEmpty);
    expect(c.session!['index'], 0);
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.activeMock!['answers'][paper.questions.first.id], 2);
    expect(reopened.activeMock!['flags'], [paper.questions.first.id]);
    expect(reopened.activeMock!['index'], 7);
    expect(
      mockRemaining(reopened.activeMock!, now.add(const Duration(days: 1))),
      97 * 60000,
    );
    await reopened.resumeMock(now: now.add(const Duration(days: 1)));
    expect(
      mockRemaining(
        reopened.activeMock!,
        now.add(const Duration(days: 1, minutes: 1)),
      ),
      96 * 60000,
    );
  });
  test('timeout refuses a late answer and submits blanks only once', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final now = DateTime.now();
    await c.startMock(paper, now: now);
    await c.chooseMockAnswer(paper.questions.first.key.first, now: now);
    await c.moveMock(1);
    await c.chooseMockAnswer(
      paper.questions[1].key.first,
      now: now.add(const Duration(minutes: 100)),
    );
    expect(c.activeMock, isNull);
    expect(c.mockHistory, hasLength(1));
    expect(c.mockHistory.single['expired'], true);
    expect(
      c.mockHistory.single['results'][paper.questions[1].id]['answer'],
      isNull,
    );
    expect(c.attempts, hasLength(80));
    expect(
      c.mockHistory.single['subjects'][paper
          .questions
          .first
          .subject]['correct'],
      1,
    );
    await c.finishMock();
    expect(c.attempts, hasLength(80));
  });
  test('submission is atomic on disk failure and cannot replace normal checkpoints', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final practice = bank.papers.firstWhere(
      (p) => p.subject == 'realtor-civil',
    );
    await c.openPaper(practice);
    await c.next();
    await c.star(paper.questions.first.id);
    await c.startMock(paper);
    await c.chooseMockAnswer(paper.questions.first.key.first);
    final before = c.export();
    storage.fail = true;
    await expectLater(c.finishMock(), throwsStateError);
    expect(c.export(), before);
    expect(c.attempts, isEmpty);
    storage.fail = false;
    await c.finishMock();
    expect(c.paperCheckpoint(practice)!['index'], 1);
    expect(c.bookmarks, contains(paper.questions.first.id));
    expect(c.mockHistory, hasLength(1));
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.mockHistory, hasLength(1));
    expect(reopened.activeMock, isNull);
  });
  test(
    'per subject failure is retained even when overall average reaches sixty',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.startMock(paper);
      // Forty correct in subject one and fourteen in subject two: average 67.5,
      // second subject 35, so the per subject minimum is not met.
      for (var i = 0; i < 54; i++) {
        await c.moveMock(i);
        await c.chooseMockAnswer(paper.questions[i].key.first);
      }
      await c.finishMock();
      expect(c.mockHistory.single['score'], 67.5);
      expect(c.mockHistory.single['thresholdMet'], false);
    },
  );
  test('Hann uses original variable points rather than a normalized question count', () async {
    final h = buildTimedExams(bank)
        .firstWhere((p) => p.profile == 'hann-advanced');
    expect(h.minutes, 80);
    expect(h.expected, 50);
    expect(h.available, true);
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.startMock(h);
    final index = h.questions.indexWhere((q) => q.data['points'] == 3);
    await c.moveMock(index);
    await c.chooseMockAnswer(h.questions[index].key.first);
    await c.finishMock();
    expect(c.mockHistory.single['score'], 3);
  });
  test(
    'active mock stays local during merge and finished history deduplicates',
    () async {
      final a = await StudyController.load(MemoryStorage(), bank);
      await a.startMock(paper);
      await a.finishMock();
      await a.startMock(paper);
      final b = await StudyController.load(MemoryStorage(), bank);
      await b.startMock(paper);
      await b.finishMock();
      final before = a.activeMock!['id'];
      await a.mergeBackup(b.export());
      await a.mergeBackup(b.export());
      expect(a.activeMock!['id'], before);
      expect(a.mockHistory, hasLength(2));
      final shared = syncItems(a.state).keys
          .where((k) => k.startsWith('mock:'));
      expect(shared, hasLength(2));
      expect(shared, isNot(contains('mock:$before')));
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(a.export());
      expect(restored.activeMock!['id'], before);
      expect(restored.mockHistory, hasLength(2));
    },
  );
  test('old backups migrate while corrupt drafts are rejected before replacing state', () async {
    final old = initialState()
      ..remove('mobileMock')
      ..remove('mobileMockHistory');
    expect(parseState(jsonEncode(old))['mobileMockHistory'], isEmpty);
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.startMock(paper);
    for (final field in [
      'remainingMs',
      'answers',
      'revisions',
      'flags',
      'index',
    ]) {
      final broken = jsonDecode(c.export()) as Map<String, dynamic>;
      final m = broken['mobileMock'];
      if (field == 'remainingMs') m[field] = -1;
      if (field == 'answers') m[field] = {'unknown': 0};
      if (field == 'revisions') m[field] = {};
      if (field == 'flags') m[field] = ['unknown'];
      if (field == 'index') m[field] = 80;
      expect(
        () => parseState(jsonEncode(broken)),
        throwsFormatException,
        reason: field,
      );
    }
  });
  test(
    'changed grading revision blocks resume and preserves original answers',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.startMock(paper);
      c.activeMock!['revisions'][paper.questions.first.id] = 9999;
      expect(c.validMock, false);
      await expectLater(c.finishMock(), throwsStateError);
      expect(c.activeMock, isNotNull);
      expect(c.mockHistory, isEmpty);
      await c.archiveMock();
      expect(c.activeMock, isNull);
      expect(c.state['mobileMockArchive'], hasLength(1));
      final restored = parseState(c.export());
      expect(
        restored['mobileMockArchive'].single['revisions'][paper
            .questions
            .first
            .id],
        9999,
      );
      await c.startMock(paper);
      expect(c.validMock, true);
    },
  );
  test(
    'cold restart finalizes an elapsed running exam from persisted wall time',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.startMock(
        paper,
        now: DateTime.now().subtract(const Duration(minutes: 101)),
      );
      final reopened = await StudyController.load(storage, bank);
      expect(reopened.activeMock, isNull);
      expect(reopened.mockHistory.single['expired'], true);
      expect(reopened.attempts, hasLength(80));
      final again = await StudyController.load(storage, bank);
      expect(again.mockHistory, hasLength(1));
      expect(again.attempts, hasLength(80));
    },
  );
  test(
    'merging a submitted copy of the active run never duplicates grading',
    () async {
      final local = await StudyController.load(MemoryStorage(), bank);
      await local.startMock(paper);
      await local.chooseMockAnswer(0);
      final remote = await StudyController.load(MemoryStorage(), bank);
      await remote.restore(local.export());
      await remote.finishMock();
      await local.chooseMockAnswer(1);
      await local.mergeBackup(remote.export());
      expect(local.activeMock, isNotNull);
      expect(local.mockHistory, hasLength(1));
      await local.finishMock();
      expect(local.activeMock, isNull);
      expect(local.mockHistory, hasLength(1));
      expect(local.attempts, hasLength(80));
      expect(
        local.state['mobileMockArchive'].single['answers'][paper
            .questions
            .first
            .id],
        1,
      );
      expect(parseState(local.export())['mobileMockHistory'], hasLength(1));
    },
  );
}
