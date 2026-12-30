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
    'local A papers keep distinct answers and checkpoints after restore',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('civil-9', ['local']);
      final papers = c.myPapers
          .where(
            (p) => p.year == 2021 && ['civil', 'mechanics'].contains(p.subject),
          )
          .toList();
      expect(papers, hasLength(2));
      for (final paper in papers) {
        expect(paper.booklet, 'A');
        expect(paper.questions, hasLength(20));
        expect(paper.partiallyReviewed, false);
        await c.openPaper(paper);
        for (final q in paper.questions) {
          expect(q.id, startsWith('official-2021-local-'));
          await c.answer(q, q.key.single, 'sure');
          if (q != paper.questions.last) await c.next();
        }
      }
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(c.export());
      expect(restored.attempts, hasLength(40));
      expect(restored.attempts.every((a) => a['correct'] == true), true);
      for (final paper in papers) {
        expect(restored.paperCheckpoint(paper)!['index'], 19);
        final national =
            bank.paperForQuestion[paper.questions.first.id.replaceFirst(
              'local',
              'national',
            )]!;
        expect(restored.paperCheckpoint(national), isNull);
      }
    },
  );

  testWidgets('local influence lines and reviewed equations fit a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final id in [
      'mechanics-03',
      'mechanics-05',
      'mechanics-12',
      'mechanics-13',
      'mechanics-20',
      'civil-09',
    ]) {
      final q = bank.byId['official-2021-local-$id']!;
      expect(q.data['answerLabelsOnly'], isTrue);
      if (id == 'mechanics-20') expect(q.body, contains(r'\omega'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      if (id == 'mechanics-03') {
        expect(q.options.toSet(), hasLength(4));
        expect(find.byType(Image), findsNWidgets(5));
      } else {
        expect(find.byType(Math), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
