import 'dart:math';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:gongbu_mobile/hann_papers.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<PracticeItem> all;
  setUpAll(() async {
    all = await practiceItems(await loadPaperCatalog());
  });
  test('maps each verified police and fire question, including shared public numbers', () {
    final police = all.where((q) => q.guide['agency'] == '경찰청');
    expect(police.length, 1619);
    expect(police.where((q) => q.pdf != null).length, 899);
    expect(
      police.where(
        (q) => q.date == '2022-08-20' && q.subject == '경찰학' && q.number == 31,
      ),
      isEmpty,
    );
    expect(
      police
          .expand((q) => q.alerts)
          .where((s) => s.startsWith('시험 뒤 변경'))
          .length,
      165,
    );
    expect(
      police.expand((q) => q.alerts).where((s) => s.startsWith('검토 대기')).length,
      62,
    );
    expect(all.map((q) => q.pdf?.sha).whereType<String>().toSet().length, 13);
    for (final q in all) {
      if (q.pdf != null) {
        expect(q.page, inInclusiveRange(1, q.pdf!.pages));
      }
      expect([1, 2, 3, 4].any(q.accepts), isTrue);
      expect(q.accepts(null), isFalse);
    }
    final fire = all.where((q) => q.guide['agency'] == '소방청');
    expect(fire.map((q) => (q.subject, q.item['number'])).toSet().length, 210);
    for (final (field, subject, first, last) in [
      ('화학', '화학개론', 33, 40),
      ('정보통신', '컴퓨터일반', 41, 46),
      ('구급', '응급처치학개론', 24, 32),
    ]) {
      final mock = practiceMock(all, fire: true, special: true, field: field);
      expect(mock, hasLength(65));
      expect(mock.take(25).map((q) => q.subject), everyElement('소방학개론'));
      final section = mock.skip(25);
      expect(section.map((q) => q.subject), everyElement(subject));
      expect(section.map((q) => q.number), List.generate(40, (i) => i + 1));
      expect(section.first.page, first);
      expect(section.last.page, last);
      for (final q in section) {
        if (field != '구급') {
          expect(q.guide['solutionCount'], 40);
          expect(q.item['summary'], startsWith('문제지 ${q.page! - 4}쪽'));
          expect(q.item['notes'], hasLength(4));
        } else if (q.item['summary'] == null) {
          expect(q.item['reason'], contains('공식 정답은'));
        }
      }
      expect(
        section.where((q) => q.item['summary'] == null),
        hasLength(field == '구급' ? 4 : 0),
      );
    }
    for (final (subject, key) in [
      ('화학개론', '2411132433332412342432214212414312143443'),
      ('컴퓨터일반', '3334431331334322242214141131234111214112'),
    ]) {
      expect(
        fire
            .where((q) => q.subject == subject)
            .map((q) => q.item['answer'])
            .join(),
        key,
      );
    }
    final special = practiceMock(all, fire: true, special: true);
    expect(special.length, 65);
    expect(special.where((q) => q.subject == '소방관계법규').length, 40);
    final mock = practiceMock(all, fire: true);
    expect(mock.length, 75);
    final law = mock.where((q) => q.subject == '소방관계법규');
    expect(law.map((q) => q.number), List.generate(25, (i) => i + 1));
    expect(law.last.item['number'], 38);
    expect(law.last.page, 17);
    expect(
      practiceMock(
        all.where((q) => q.name == '2026 소방 경채').toList(),
        fire: true,
      ),
      isEmpty,
    );
  });
  test('police mixed mocks preserve quotas, use multiple dates and never duplicate items', () {
    for (var seed = 0; seed < 20; seed++) {
      final mock = practiceMock(all, random: Random(seed));
      expect(mock.toSet().length, 100);
      for (final e in {'헌법': 20, '형사법': 40, '경찰학': 40}.entries) {
        final section = mock.where((q) => q.subject == e.key);
        expect(section.length, e.value);
        expect(section.map((q) => q.date).toSet().length, 9);
      }
    }
    expect(
      practiceMock(all.where((q) => q.date == '2022-08-20').toList()),
      isEmpty,
    );
    expect(
      practiceMock(all.where((q) => q.date == '2023-08-19').toList()).length,
      100,
    );
  });
  testWidgets(
    'timer grades blank answers and retries mistakes without revealing answers early',
    (tester) async {
      final items = all.take(2).toList();
      await tester.pumpWidget(
        MaterialApp(
          home: PracticeReader(
            items: items,
            saved: const {},
            timed: true,
            now: tester.binding.clock.now,
          ),
        ),
      );
      expect(find.text(items.first.item['topic']), findsNothing);
      await tester.tap(find.text('${items.first.item["answer"]}번'));
      await tester.pump();
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(find.text('정답 1 / 2'), findsOneWidget);
      await tester.tap(find.text('오답·미응답 1문항 다시 풀기'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 1'), findsOneWidget);
    },
  );
  testWidgets(
    'fire solutions and pending reasons appear only after submission',
    (tester) async {
      for (final (name, n, answer) in [
        ('화학개론', 1, 2),
        ('컴퓨터일반', 40, 2),
        ('응급처치학개론', 5, 2),
      ]) {
        final q = all.singleWhere(
          (e) =>
              e.subject == name && e.number == n && e.guide['agency'] == '소방청',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: PracticeReader(
              key: ValueKey(name),
              items: [q],
              saved: const {},
            ),
          ),
        );
        final text = (q.item['reason'] ?? q.item['summary']) as String;
        expect(find.text(text), findsNothing);
        await tester.tap(find.text('$answer번'));
        await tester.pump();
        await tester.tap(find.text('채점'));
        await tester.pumpAndSettle();
        if (find.text('제출').evaluate().isNotEmpty) {
          await tester.tap(find.text('제출'));
        }
        await tester.pumpAndSettle();
        expect(find.text('정답 1 / 1'), findsOneWidget);
        await tester.tap(find.byType(ActionChip).first);
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        if (name == '응급처치학개론') {
          expect(find.text('공식 정답 · 해설 검토 중'), findsOneWidget);
        } else {
          expect(find.text(q.item['topic']), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('소방 경채 해설 답안지는 공식 쪽수를 안내하고 미응답을 포함한다', (tester) async {
    for (final (subject, choice, location) in [
      ('화학개론', 2, '29~36쪽'),
      ('컴퓨터일반', 3, '37~42쪽'),
    ]) {
      final q = all.firstWhere(
        (q) => q.guide['agency'] == '소방청' && q.subject == subject,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PaperSheet(key: ValueKey(subject), guide: q.guide),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(location), findsOneWidget);
      expect(find.text('문제지·정답 공고'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('answer-1-$choice')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('채점하기'));
      await tester.pumpAndSettle();
      expect(find.text('미응답 39문항'), findsOneWidget);
      await tester.tap(find.text('제출'));
      await tester.pumpAndSettle();
      expect(find.text('정답 1/40'), findsOneWidget);
      await tester.tap(find.text('1번 · 정답'));
      await tester.pumpAndSettle();
      expect(find.text(q.item['summary']), findsOneWidget);
      for (final note in q.item['notes']) {
        expect(find.text(note), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('review exposes linked changes only after submission', (
    tester,
  ) async {
    final q = all.firstWhere((q) => q.alerts.isNotEmpty);
    await tester.pumpWidget(
      MaterialApp(
        home: PracticeReader(items: [q], saved: const {}),
      ),
    );
    expect(find.text(q.alerts.first), findsNothing);
    await tester.tap(find.text('채점'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ActionChip).first);
    await tester.pumpAndSettle();
    expect(find.text(q.alerts.first), findsOneWidget);
  });

  test(
    'mistakes survive reload and merge, shared fire questions are unique',
    () async {
      final bank = await QuestionBank.load();
      final store = MemoryStorage();
      final c = await StudyController.load(store, bank);
      final q = all.firstWhere(
        (q) => q.name == '2026 소방 공채' && q.subject == '소방관계법규' && q.number == 4,
      );
      await c.recordPaper([q], {});
      final restored = await StudyController.load(store, bank);
      expect(restored.uniformMistakes(all, {}).length, 1);
      final old = restored.state;
      await restored.recordPaper([q], {0: q.item['answer'] as int});
      expect(restored.uniformMistakes(all, {}), isEmpty);
      expect(
        mergeStudyRecords(
          restored.state,
          old,
        )['mobilePaperResults'][q.recordKey]['choice'],
        q.item['answer'],
      );
      expect(
        () => parseState(
          jsonEncode({
            ...old,
            'mobilePaperResults': {
              'x': {'at': 1, 'choice': 6},
            },
          }),
        ),
        throwsFormatException,
      );
    },
  );
  testWidgets(
    'saved PDF uses the mapped page and opens without an external viewer',
    (tester) async {
      final q = all.firstWhere(
        (q) => q.date == '2023-08-19' && q.subject == '형사법',
      );
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ExamFiles.channel, (call) async {
        calls.add(call);
        return base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIW2P4//8/AwAI/AL+KDvH2AAAAABJRU5ErkJggg==',
        );
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ExamFiles.channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PracticeReader(items: [q], saved: {q.pdf!.sha}),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls.single.method, 'render');
      expect(calls.single.arguments['region'], [1, 0, 0, 1456, 2064]);
      await tester.tap(find.byTooltip('다음 쪽'));
      await tester.pumpAndSettle();
      expect(calls.last.arguments['region'][0], 2);
      expect(find.text('눌러서 확대'), findsOneWidget);
    },
  );

  testWidgets(
    'small phone offers subject and timed practice with no PDF installed',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        ExamFiles.channel,
        (call) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(ExamFiles.channel, null),
      );
      tester.view.physicalSize = const Size(330, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: UniformPractice(catalog: Future.value(all))),
      );
      await tester.pumpAndSettle();
      expect(find.text('경찰·소방 기출 연습'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '소방'));
      await tester.pumpAndSettle();
      final launch = find.text('공채 모의고사 · 75문항 / 75분');
      await tester.ensureVisible(launch);
      await tester.tap(launch);
      await tester.pumpAndSettle();
      expect(find.text('75:00'), findsOneWidget);
      expect(find.text('1 / 75'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
