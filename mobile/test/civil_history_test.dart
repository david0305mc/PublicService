import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
    '2021 mechanics preserves 20 answers, official key and backup checkpoint',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('civil-9', ['national']);
      final paper = c.myPapers.singleWhere(
        (p) => p.year == 2021 && p.subject == 'mechanics',
      );
      expect(paper.questions, hasLength(20));
      expect(paper.booklet, '나');
      expect(paper.partiallyReviewed, false);
      expect(
        paper.questions.map((q) => q.data['number']),
        List.generate(20, (i) => i + 1),
      );
      final spring = paper.questions[6];
      expect(spring.id, 'official-2021-national-mechanics-07');
      expect(spring.key, [1]);
      expect(spring.data['explanation'], contains('5~11 N'));
      await c.openPaper(paper);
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
      final older = bank.byId['official-2022-national-mechanics-01']!;
      expect(older.revision, 1);
    },
  );

  for (final (addedId, offset) in [
    ('official-2021-national-mechanics-07', 6),
    ('official-2026-national-management-14', 13),
  ]) {
    test(
      'old $addedId paper resumes on the same original after load and restore',
      () async {
        final c = await StudyController.load(MemoryStorage(), bank);
        final paper = bank.paperForQuestion[addedId]!;
        final added = paper.questions[offset].id;
        final following = paper.questions[offset + 1];
        await c.openPaper(paper);
        await c.answer(
          paper.questions.first,
          paper.questions.first.key.single,
          'sure',
        );
        await c.star(following.id);
        final old = jsonDecode(c.export());
        for (final checkpoint in [
          old['mobileSession'],
          old['mobilePaperSessions'][paper.id],
        ]) {
          checkpoint['ids'].removeAt(offset);
          checkpoint['revisions'].remove(added);
          checkpoint['index'] = offset;
        }
        final backup = jsonEncode(old);
        final loaded = await StudyController.load(
          MemoryStorage()..value = backup,
          bank,
        );
        await c.restore(backup);
        for (final controller in [loaded, c]) {
          for (final session in [
            controller.session!,
            controller.paperCheckpoint(paper)!,
          ]) {
            expect(session['ids'][session['index']], following.id);
            expect(session['ids'][offset], added);
            expect(session['answers'].containsKey(added), false);
            expect(
              session['answers'].containsKey(paper.questions.first.id),
              true,
            );
          }
          expect(controller.state['bookmarks'], contains(following.id));
          await controller.openPaper(paper);
          expect(controller.session!['index'], offset + 1);
          expect(controller.attempts, hasLength(1));
        }
      },
    );
  }

  testWidgets('2021 influence line choices load on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final spring = bank.byId['official-2021-national-mechanics-07']!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: PaperHtml(spring.body)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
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
