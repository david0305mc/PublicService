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
  for (final year in [2026, 2025, 2024]) {
    test(
      '$year national and local papers restore all 80 graded answers',
      () async {
        final c = await StudyController.load(MemoryStorage(), bank);
        await c.configureExam('computer-9', ['national', 'local']);
        final papers = c.myPapers
            .where(
              (p) =>
                  p.year == year &&
                  ['computer', 'security'].contains(p.subject),
            )
            .toList();
        expect(papers, hasLength(4));
        for (final p in papers) {
          expect(p.questions, hasLength(20));
          expect(p.partiallyReviewed, isFalse);
          expect(
            p.booklet,
            {
              2026: ['가', 'D'],
              2025: ['나', 'B'],
              2024: ['가', 'C'],
            }[year]![p.questions.first.id.contains('-local-') ? 1 : 0],
          );
          await c.openPaper(p);
          await c.star(p.questions.first.id);
          for (final q in p.questions) {
            expect(q.key, hasLength(1));
            await c.answer(q, q.key.single, 'sure');
            if (q != p.questions.last) await c.next();
          }
        }
        final restored = await StudyController.load(MemoryStorage(), bank);
        await restored.restore(c.export());
        expect(restored.attempts, hasLength(80));
        expect(restored.attempts.every((a) => a['correct'] == true), isTrue);
        for (final p in papers) {
          const total = 20;
          expect(restored.paperTotal(p), total);
          expect(restored.paperDone(p), total);
          expect(restored.paperCorrect(p), total);
          expect(restored.paperCheckpoint(p)!['index'], 19);
          expect(restored.state['bookmarks'], contains(p.questions.first.id));
        }
      },
    );
  }
  testWidgets(
    'national code, original table and nested blanks at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final id in [
        'computer-10',
        'computer-13',
        'computer-16',
        'computer-18',
        'computer-20',
        'security-17',
      ]) {
        final q = bank.byId['official-2026-national-$id']!;
        expect(q.body, contains('paper-choices'));
        if (id == 'computer-13') expect(q.body, contains('<table'));
        if (id == 'computer-18') {
          expect(
            q.body,
            contains('&nbsp;&nbsp;&nbsp;&nbsp;while low &lt; high'),
          );
        }
        if (id == 'security-17') expect(q.body, contains('(가)는 기밀성'));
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

  testWidgets('2026 original diagram and PDF zoom at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final id in [
      '2024-local-computer-09',
      '2024-national-computer-16',
      '2025-local-computer-20',
      '2025-national-computer-10',
      'national-security-14',
      'local-computer-12',
      'local-computer-18',
      'local-security-03',
      'local-security-18',
    ]) {
      final q = bank
          .byId[id.startsWith('20') ? 'official-$id' : 'official-2026-$id']!;
      expect(q.data['answerLabelsOnly'], isTrue);
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      for (final media in q.data['media']) {
        final path = media['path'];
        await tester.runAsync(
          () => precacheImage(
            AssetImage('assets/bank/$path'),
            tester.element(find.byType(Scaffold)),
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(Image),
        findsNWidgets(
          id.endsWith('computer-09')
              ? 5
              : id.endsWith('computer-20')
              ? 4
              : 1,
        ),
      );
      expect(
        q.body.contains('paper-choices'),
        id.startsWith('national') || id.startsWith('2025'),
      );
      if (id == 'local-computer-12') {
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
