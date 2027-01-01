import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await (await QuestionBank.load()).withBundledHistory();
  });
  test('preview is opt-in and timed sessions never reveal hints', () async {
    sqfliteFfiInit();
    final db = await SqliteStudyStorage.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.database.close);
    final c = await StudyController.load(db, bank);
    final multi = bank.byId['official-2023-national-design-09']!;
    final law = bank.byId['official-2025-national-admin-07']!;
    final pending = bank.byId['official-2026-local-localtax-17']!;
    final voided = bank.byId['official-2022-national-electrical-08']!;
    expect(voided.canPractice, isFalse);
    expect(c.visibleStatuses(voided, submitted: false), [
      QuestionStatus.unscored,
    ]);
    for (final q in [multi, law, pending]) {
      expect(c.visibleStatuses(q, submitted: false), isEmpty);
      expect(c.visibleStatuses(q, submitted: true), isNotEmpty);
    }
    for (final o in StatusOption.values) {
      await c.setStatusOption(o, !o.initial);
    }
    final saved = await StudyController.load(db, bank);
    for (final o in StatusOption.values) {
      expect(saved.statusEnabled(o), !o.initial);
    }
    for (final q in [multi, law]) {
      expect(saved.visibleStatuses(q, submitted: false), isNotEmpty);
      expect(saved.visibleStatuses(q, submitted: false, timed: true), isEmpty);
    }
    expect(saved.visibleStatuses(voided, submitted: false), isEmpty);
    expect(saved.visibleStatuses(pending, submitted: true), isEmpty);
    expect(pending.key, [1]);
  });
  test(
    'default fixed draws preserve quota, exclude blanket decisions and persist',
    () async {
      final store = MemoryStorage();
      final c = await StudyController.load(store, bank);
      final round = bank.timedExams.firstWhere(
        (p) => p.questions.any((q) => q.id == 'hann-63-advanced-42'),
      );
      final draw = c.fixedDraw(round)!;
      expect(draw.length, 50);
      expect(draw.map((q) => q.id).toSet().length, 50);
      expect(draw[41].id, isNot(round.questions[41].id));
      expect(draw[41].data['unit'], round.questions[41].data['unit']);
      expect(draw[41].data['points'], round.questions[41].data['points']);
      expect(draw.every((q) => q.mockEligible), isTrue);
      await c.startMock(round);
      final resumed = await StudyController.load(store, bank);
      expect(resumed.activeMock!['ids'], draw.map((q) => q.id).toList());
      await resumed.setStatusOption(StatusOption.exclude, false);
      expect(resumed.fixedDraw(round), same(round.questions));
      final real = bank.timedExams.firstWhere(
        (p) =>
            p.available &&
            p.questions.any(
              (q) => q.statuses.contains(QuestionStatus.allAccepted),
            ),
      );
      final q = real.questions.firstWhere(
        (q) => q.statuses.contains(QuestionStatus.allAccepted),
      );
      expect(q.autoCredit, isFalse);
      await bank.ensureLoaded([q]);
      expect(q.key, hasLength(q.options.length));
      expect(c.fixedDraw(real)!.every((q) => q.mockEligible), isTrue);
      final missing = TimedExam(
        id: 'empty',
        title: '',
        profile: 'missing',
        minutes: 10,
        expected: 50,
        subjects: round.subjects,
        questions: round.questions,
      );
      expect(c.fixedDraw(missing), isNull);
    },
  );
}
