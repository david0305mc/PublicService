import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;
import 'unsplit_bank.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('2018 national and local papers restore 79 answers and skip the voided item', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('civil-9', ['national', 'local']);
    final papers = c.myPapers
        .where(
          (p) => p.year == 2018 && ['mechanics', 'civil'].contains(p.subject),
        )
        .toList();
    expect(papers, hasLength(4));
    for (final p in papers) {
      expect(p.questions, hasLength(20));
      expect(p.partiallyReviewed, isFalse);
      expect(
        p.booklet,
        p.questions.first.id.startsWith('official-2018-local-') ? 'B' : '가',
      );
      await c.openPaper(p);
      await c.star(p.questions.first.id);
      for (final q in p.questions) {
        if (q.key.isEmpty) {
          expect(q.id, 'official-2018-local-civil-08');
          await expectLater(c.answer(q, 1, 'sure'), throwsStateError);
        } else {
          await c.answer(q, q.key.single, 'sure');
        }
        if (q != p.questions.last) await c.next();
      }
    }
    final restored = await StudyController.load(MemoryStorage(), bank);
    await restored.restore(c.export());
    expect(restored.attempts, hasLength(79));
    expect(restored.attempts.every((a) => a['correct'] == true), isTrue);
    for (final p in papers) {
      final total = p.questions.any((q) => q.key.isEmpty) ? 19 : 20;
      expect(restored.paperTotal(p), total);
      expect(restored.paperDone(p), total);
      expect(restored.paperCorrect(p), total);
      expect(restored.paperCheckpoint(p)!['index'], 19);
      expect(restored.state['bookmarks'], contains(p.questions.first.id));
    }
  });

  testWidgets('2018 full PDF questions and zoom at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final id in [
      'national-mechanics-02',
      'national-mechanics-04',
      'national-civil-07',
      'local-mechanics-20',
      'local-civil-08',
    ]) {
      final q = bank.byId['official-2018-$id']!;
      expect(q.data['answerLabelsOnly'], isTrue);
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final path = q.authored['media'].single['path'];
      await tester.runAsync(
        () => precacheImage(
          AssetImage('assets/bank/$path'),
          tester.element(find.byType(Scaffold)),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(q.body, isNot(contains('paper-choices')));
      if (id == 'national-civil-07') {
        final bounds = tester.getRect(find.byType(Image));
        expect(bounds.height, greaterThan(0));
        await tester.tapAt(bounds.topCenter + const Offset(0, 25));
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
  });
}
