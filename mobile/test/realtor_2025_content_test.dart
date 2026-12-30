import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('2025 realty forty preserve year checkpoints and restore all practice answers', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    final current = c.myPapers.singleWhere(
      (p) => p.year == 2025 && p.subject == 'realtor-realty',
    );
    final older = c.myPapers.singleWhere(
      (p) => p.year == 2024 && p.subject == 'realtor-realty',
    );
    expect(current.questions, hasLength(40));
    expect(current.partiallyReviewed, false);
    await c.openPaper(older);
    await c.answer(older.first, older.first.key.first, 'sure');
    await c.next();
    await c.openPaper(current);
    for (var i = 0; i < 40; i++) {
      final q = current.questions[i];
      await c.answer(q, q.key.first, 'sure');
      if (i < 39) await c.next();
    }
    final reopened = await StudyController.load(storage, bank);
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(reopened.export());
    expect(restored.attempts, hasLength(41));
    expect(restored.attempts.every((a) => a['correct'] == true), true);
    expect(restored.paperCheckpoint(current)!['index'], 39);
    expect(restored.paperCheckpoint(older)!['index'], 1);
    final first = buildTimedExams(bank).singleWhere(
      (p) => p.questions.first.id.startsWith('realtor-35-stage1-A-'),
    );
    expect(first.available, true);
    expect(first.questions[66].key, [0, 1, 2, 3, 4]);
  });
  testWidgets(
    '2025 corrected OCR equations Huff table and long premises render at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final n in [
        4,
        7,
        11,
        14,
        16,
        20,
        21,
        22,
        27,
        28,
        29,
        31,
        32,
        37,
        38,
        39,
        40,
      ]) {
        final q =
            bank.byId['realtor-36-stage1-A-${n.toString().padLeft(2, '0')}']!;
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
      expect(bank.byId['realtor-36-stage1-A-16']!.body, contains('<table'));
      expect(
        bank.byId['realtor-36-stage1-A-11']!.data['optionsHtml'].toString(),
        contains('mfrac'),
      );
    },
  );
}
