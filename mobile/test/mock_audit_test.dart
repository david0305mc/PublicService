import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

/// Every mock exam in the bank, sat once with all answers right and once blank.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late List<TimedExam> exams;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
    exams = [
      for (final p in bank.timedExams) ...[p, ?p.withoutHistory],
    ];
  });

  test('every exam has whole papers in order and an unlocked key', () {
    expect(exams.map((p) => p.id).toSet(), hasLength(exams.length));
    for (final p in exams.where((p) => p.available)) {
      expect(p.minutes, greaterThan(0), reason: p.id);
      expect(p.questions.map((q) => q.id).toSet(), hasLength(p.expected));
      expect(
        p.questions.map((q) => q.subject).toSet(),
        p.subjects.toSet(),
        reason: p.id,
      );
      for (final q in p.questions) {
        expect(
          q.official ||
              (q.technicalPractice && q.data['profileId'] == p.profile),
          isTrue,
          reason: q.id,
        );
        expect(q.options.length, greaterThanOrEqualTo(4), reason: q.id);
        expect(q.key.every((k) => k >= 0 && k < q.options.length), isTrue);
        expect(q.year, p.questions.first.year, reason: q.id);
      }
      if (p.profile == 'hann-advanced') {
        expect(
          p.questions.fold<int>(0, (n, q) => n + (q.data['points'] as int)),
          100,
          reason: p.id,
        );
      }
    }
  });

  test('a locked exam holds a question that cannot be graded', () {
    for (final p in exams.where((p) => !p.available)) {
      expect(
        p.questions.length < p.expected ||
            p.questions.any((q) => q.key.isEmpty || q.subjectReviewPending),
        isTrue,
        reason: p.id,
      );
    }
  });

  test('every open exam scores 100 when right and 0 when blank', () async {
    for (final p in exams.where((p) => p.available)) {
      final c = await StudyController.load(MemoryStorage(), bank);
      for (final right in [true, false]) {
        await c.setStatusOption(StatusOption.exclude, false);
        await c.startMock(p);
        expect(c.activeMock!['durationMs'], p.minutes * 60000);
        if (right) {
          await c.change((s) {
            s['mobileMock']['answers'] = <String, dynamic>{
              for (final q in p.questions) q.id: q.key.first,
            };
          });
        }
        await c.finishMock();
        final done = c.mockHistory.singleWhere(
          (m) => (m['answers'] as Map).isNotEmpty == right,
        );
        expect(done['score'], right ? 100 : 0, reason: p.id);
        expect(done['thresholdMet'], right, reason: p.id);
        expect(done['results'], hasLength(p.expected), reason: p.id);
        expect((done['subjects'] as Map).keys, p.subjects, reason: p.id);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
