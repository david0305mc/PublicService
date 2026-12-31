import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'incomplete_bank.dart';
import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('2024 public practice restores forty answers across year and subject while an incomplete mock stays locked', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage2', ['realtor-stage2']);
    final current = c.myPapers.singleWhere(
      (p) => p.year == 2024 && p.subject == 'realtor-public-law',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2023 && p.subject == 'realtor-public-law',
    );
    final broker = c.myPapers.singleWhere(
      (p) => p.year == 2024 && p.subject == 'realtor-broker',
    );
    expect(current.questions, hasLength(40));
    expect(current.partiallyReviewed, false);
    for (final p in [older, broker]) {
      await c.openPaper(p);
      await c.answer(p.first, p.first.key.first, 'sure');
      await c.next();
    }
    await c.openPaper(current);
    for (var i = 0; i < 40; i++) {
      final q = current.questions[i];
      await c.answer(q, q.key.first, 'sure');
      if (i < 39) await c.next();
    }
    final reopened = await StudyController.load(storage, bank);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.attempts, hasLength(42));
    expect(restored.attempts.every((a) => a['correct'] == true), true);
    expect(restored.paperCheckpoint(current)!['index'], 39);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    expect(restored.paperCheckpoint(broker)!['index'], 1);
    final exams = buildTimedExams(bank);
    bool firstSession(TimedExam p) =>
        p.questions.first.id.startsWith('realtor-35-stage2-session1-A-');
    final whole = exams.singleWhere(firstSession);
    expect(whole.questions, hasLength(80));
    expect(whole.available, true);
    final short = withhold(bank, 'realtor-35-stage2-session1-A-33');
    final locked = await StudyController.load(MemoryStorage(), short);
    final partial = buildTimedExams(short).singleWhere(firstSession);
    expect(partial.questions, hasLength(79));
    expect(partial.expected, 80);
    expect(partial.available, false);
    await expectLater(locked.startMock(partial), throwsStateError);
    expect(locked.activeMock, isNull);
    expect(restored.activeMock, isNull);
    final first = exams.singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage1-A-'),
    );
    expect(first.available, true);
    expect(first.questions[66].key, [0, 1, 2, 3, 4]);
  });
  testWidgets(
    '2024 public continued choices and statutory paragraph markers render at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [
        43,
        45,
        46,
        53,
        57,
        60,
        64,
        67,
        68,
        69,
        73,
        77,
        79,
        80,
      ]) {
        final q = bank.byId['realtor-35-stage2-session1-A-$n']!;
        expect(q.body, isNot(contains('<img')));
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
}
