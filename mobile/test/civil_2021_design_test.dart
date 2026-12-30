import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test(
    '2021 design saves twenty answers and keeps mechanics records distinct',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('civil-9', ['national']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2021 && p.subject == 'civil',
      );
      final mechanics = c.myPapers.singleWhere(
        (p) => p.year == 2021 && p.subject == 'mechanics',
      );
      expect(paper.booklet, '나');
      expect(paper.questions, hasLength(20));
      expect(paper.partiallyReviewed, false);
      expect(mechanics.questions, hasLength(20));
      expect(mechanics.partiallyReviewed, false);
      await c.openPaper(paper);
      await c.star(paper.questions[17].id);
      for (var i = 0; i < paper.questions.length; i++) {
        final q = paper.questions[i];
        await c.answer(q, q.key.single, 'sure');
        if (i + 1 < paper.questions.length) await c.next();
      }
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(c.export());
      expect(restored.attempts, hasLength(20));
      expect(restored.attempts.every((a) => a['correct'] == true), true);
      expect(restored.paperCheckpoint(paper)!['index'], 19);
      expect(restored.state['bookmarks'], contains(paper.questions[17].id));
      expect(restored.paperCheckpoint(mechanics), isNull);
    },
  );
  testWidgets(
    '2021 source loss table and sigma formula remain readable at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.byId['official-2021-national-civil-07']!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      for (final value in ['27.0', '34.0', '49.0', '25.0']) {
        expect(find.text(value, findRichText: true), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      for (final number in ['06', '18']) {
        final formula = bank.byId['official-2021-national-civil-$number']!;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: PaperHtml(formula.body)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Math), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
