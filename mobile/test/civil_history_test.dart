import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.load();
  });
  test(
    '2021 mechanics preserves 19 answers, missing number and backup checkpoint',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('civil-9', ['national']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2021 && p.subject == 'mechanics',
      );
      expect(paper.questions, hasLength(19));
      expect(paper.booklet, '나');
      expect(paper.partiallyReviewed, true);
      expect(paper.questions.map((q) => q.data['number']), [
        1,
        2,
        3,
        4,
        5,
        6,
        8,
        9,
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20,
      ]);
      expect(
        bank.byId.containsKey('official-2021-national-mechanics-07'),
        false,
      );
      await c.openPaper(paper);
      for (var i = 0; i < paper.questions.length; i++) {
        final q = paper.questions[i];
        await c.answer(q, q.key.single, 'sure');
        if (i + 1 < paper.questions.length) await c.next();
      }
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(c.export());
      expect(restored.attempts, hasLength(19));
      expect(restored.attempts.every((a) => a['correct'] == true), true);
      expect(restored.paperCheckpoint(paper)!['index'], 18);
      final older = bank.byId['official-2022-national-mechanics-01']!;
      expect(older.revision, 1);
    },
  );

  testWidgets('2021 influence line choices load on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final q = bank.byId['official-2021-national-mechanics-15']!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });
}
