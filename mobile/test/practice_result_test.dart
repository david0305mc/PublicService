import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());

  test('separate only standalone choices across the entire bank', () {
    for (final q in bank.questions) {
      final view = q.presentation;
      expect(view.stem, isNot(contains('paper-choices')), reason: q.id);
      if (q.body.contains('paper-choices') ||
          q.data['answerLabelsOnly'] != true) {
        expect(view.choices, hasLength(q.options.length), reason: q.id);
      } else {
        expect(view.choices, isEmpty, reason: q.id);
        expect(view.stem, q.body);
      }
      for (final tag in ['<img ', '<u>', '<math ', '<table ']) {
        if (q.body.contains('paper-choices')) {
          expect(
            tag.allMatches(view.stem + view.choices.join()).length,
            tag.allMatches(q.body).length,
            reason: q.id,
          );
        }
      }
    }
    final view = bank.byId['official-2026-national-education-01']!.presentation;
    expect(view.stem, contains('석전제'));
    expect(view.stem, isNot(contains('향교')));
    expect(view.choices.first, '향교(鄕校)');
    expect(
      bank.byId['official-2025-national-english-12']!.presentation.stem,
      contains('④<u>including</u>'),
    );
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      270,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'phone: image answer, fixed actions, grading and device font preference',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 760);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      final q = bank.questions.firstWhere(
        (q) =>
            q.presentation.choices.isEmpty &&
            q.body.contains('<img ') &&
            q.key.length == 1 &&
            q.choiceNotes.length >= 4,
      );
      await c.start([q, bank.byId['official-2026-national-education-01']!]);
      await t.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('글자 크기'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(CheckedPopupMenuItem<int>, '크게'));
      await t.pumpAndSettle();
      expect((await StudyController.load(storage, bank)).readerSize, 19);
      final image = find
          .descendant(of: find.byType(PaperHtml), matching: find.byType(Image))
          .first;
      // Asset decoding runs outside the widget test clock.
      final zoom = find
          .ancestor(of: image, matching: find.byType(InkWell))
          .first;
      t.widget<InkWell>(zoom).onTap!();
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final wrong = (q.key.first + 1) % q.options.length;
      await t.tap(find.byKey(ValueKey('practice-option-$wrong')).last);
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('헷갈려요'));
      await t.pumpAndSettle();
      await t.tap(find.text('채점하기').hitTestable());
      await t.pumpAndSettle();
      expect(c.attempts.single['confidence'], 'unsure');
      expect(find.text('내 답 ${wrong + 1}번').hitTestable(), findsOneWidget);
      expect(find.text('핵심 해설'), findsOneWidget);
      expect(find.text('나머지 선택지 해설'), findsOneWidget);
      await t.tap(find.text('문제 다시 보기'));
      await t.pumpAndSettle();
      expect(find.byType(PaperHtml), findsWidgets);
      await t.tap(find.text('다음 문제').hitTestable());
      await t.pumpAndSettle();
      expect(find.text('채점하기').hitTestable(), findsOneWidget);
      expect(c.attempts, hasLength(1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'education paper, review, retry only mistakes, retain earlier attempts',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final storage = MemoryStorage();
      final first = bank.byId['official-2026-national-education-01']!;
      final paper = bank.paperForQuestion[first.id]!;
      final c = await StudyController.load(storage, bank);
      await c.openPaper(paper);
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      final wrong = find.byKey(const ValueKey('practice-option-1'));
      await tap(tester, wrong);
      await tap(tester, find.text('채점하기'));
      expect(find.text('내 답 · 오답'), findsOneWidget);
      await tap(tester, find.text('다음 문제'));
      await tester.pumpWidget(const SizedBox());
      for (final q in paper.questions.skip(1)) {
        await c.answer(q, q.key.first, 'sure');
        if (q != paper.questions.last) await c.next();
      }
      final resumed = await StudyController.load(storage, bank);
      await tester.pumpWidget(MaterialApp(home: Reader(controller: resumed)));
      await tester.pumpAndSettle();
      await tap(tester, find.text('학습 마치기'));
      expect(find.text('95점'), findsOneWidget);
      expect(find.text('정답 19개 · 오답 1개 · 정답률 95%'), findsOneWidget);
      expect(resumed.session, isNull);
      await tap(tester, find.byKey(const ValueKey('result-1')));
      expect(find.text('내 답 2번 · 정답 1번'), findsOneWidget);
      expect(find.text('내 답 · 오답'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.text('전체 해설 보기'));
      expect(find.text('1번 · 오답'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('2번 · 정답'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.text('오답만 다시 풀기'));
      expect(resumed.sessionQuestions, [first]);
      expect(resumed.session!['answers'], isEmpty);
      expect(resumed.attempts, hasLength(20));
      await tap(tester, find.byKey(const ValueKey('practice-option-0')));
      await tap(tester, find.text('채점하기'));
      await tap(tester, find.text('학습 마치기'));
      expect(find.text('100점'), findsOneWidget);
      expect(find.text('오답만 다시 풀기'), findsNothing);
      expect(
        (await StudyController.load(storage, bank)).attempts,
        hasLength(21),
      );
    },
  );

  testWidgets(
    'multiple correct answers and void questions use the graded denominator',
    (tester) async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final multi = bank.questions.firstWhere((q) => q.key.length > 1);
      final excluded = bank.questions.firstWhere((q) => q.key.isEmpty);
      await c.start([multi, excluded]);
      await c.answer(multi, multi.key.last, 'sure');
      await c.next();
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      await tap(tester, find.text('학습 마치기'));
      expect(find.text('100점'), findsOneWidget);
      expect(find.text('채점 제외 1개'), findsOneWidget);
      expect(find.text('오답만 다시 풀기'), findsNothing);
    },
  );

  testWidgets(
    'mock review shows standalone choices once and uses the submitted key',
    (tester) async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final q = bank.byId['official-2026-national-education-01']!;
      await tester.pumpWidget(
        MaterialApp(
          home: MockResultScreen(
            controller: c,
            result: {
              'title': '모의고사',
              'score': 0,
              'subjects': {},
              'ids': [q.id],
              'revisions': {q.id: q.revision + 1},
              'results': {
                q.id: {
                  'correct': false,
                  'answer': 0,
                  'key': [1],
                },
              },
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('1번 · 오답'));
      final blocks = tester
          .widgetList<PaperHtml>(find.byType(PaperHtml))
          .map((v) => v.html);
      expect(blocks.where((v) => v.contains('향교')), hasLength(1));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('practice-option-0')),
          matching: find.text('내 답 · 오답'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('practice-option-1')),
          matching: find.text('정답'),
        ),
        findsOneWidget,
      );
    },
  );
}
