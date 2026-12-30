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
    '2019 national and local papers restore eighty independent answers',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('civil-9', ['national', 'local']);
      final papers = c.myPapers
          .where(
            (p) => p.year == 2019 && ['mechanics', 'civil'].contains(p.subject),
          )
          .toList();
      expect(papers, hasLength(4));
      for (final p in papers) {
        expect(p.questions, hasLength(20));
        expect(p.partiallyReviewed, isFalse);
        expect(
          p.booklet,
          p.questions.first.id.startsWith('official-2019-local-') ? 'A' : '나',
        );
        await c.openPaper(p);
        await c.star(p.questions.first.id);
        for (final q in p.questions) {
          await c.answer(q, q.key.single, 'sure');
          if (q != p.questions.last) await c.next();
        }
      }
      final restored = await StudyController.load(MemoryStorage(), bank);
      await restored.restore(c.export());
      expect(restored.attempts, hasLength(80));
      expect(restored.attempts.every((a) => a['correct'] == true), isTrue);
      for (final p in papers) {
        expect(restored.paperCheckpoint(p)!['index'], 19);
        expect(restored.state['bookmarks'], contains(p.questions.first.id));
      }
    },
  );

  testWidgets('2019 equations and diagram choices at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final id in [
      'national-mechanics-02',
      'national-mechanics-04',
      'national-civil-04',
      'local-mechanics-20',
      'local-civil-17',
    ]) {
      final q = bank.byId['official-2019-$id']!;
      expect(q.data['answerLabelsOnly'], isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(Image),
        findsNWidgets(id == 'national-mechanics-04' ? 5 : 1),
      );
      if (id == 'national-mechanics-02') {
        expect(find.byType(Math), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    }
  });
}
