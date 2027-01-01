import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Driving pairs require both options and preserve PDF numbers', () async {
    final guide = (await loadExamGuides()).singleWhere(
      (g) => g['subject'] == '운전면허 학과시험 · 두 답 모두 고르기',
    );
    final items = guide['items'] as List;
    expect(items.length, 116);
    expect(items.first['number'], 8);
    expect(items.last['number'], 1120);
    expect(guide['instructions'], contains('모두'));
    for (final q in items) {
      expect(q['notes'].length, 4);
      final label = guideAnswerLabel(q['answer']);
      expect(label, matches(RegExp(r'^공식 정답 [1-4]·[1-4]번$')));
      expect(label, isNot(contains('또는')));
    }
    final item = items.singleWhere((q) => q['number'] == 389);
    expect(guideAnswerLabel(item['answer']), '공식 정답 1·3번');
  });

  test('Driving signs include one required pair at 931', () async {
    final guide = (await loadExamGuides()).singleWhere(
      (g) => g['subject'] == '운전면허 학과시험 · 표지·노면표시와 계기판',
    );
    final items = guide['items'] as List;
    expect(items.length, 100);
    for (final (index, q) in items.indexed) {
      expect(q['number'], index + 866);
      expect(q['notes'].length, 4);
      if (q['number'] == 931) {
        expect(guideAnswerLabel(q['answer']), '공식 정답 3·4번');
      } else {
        expect(q['answer'], isA<int>());
      }
    }
  });

  test('Driving photos keep both answers and skip ambiguous 738', () async {
    final guide = (await loadExamGuides()).singleWhere(
      (g) => g['subject'] == '운전면허 학과시험 · 사진 문제',
    );
    final items = guide['items'] as List;
    expect(items.length, 99);
    expect(guide['instructions'], contains('738'));
    for (final (i, q) in items.indexed) {
      expect(q['number'], i + (i < 57 ? 681 : 682));
      expect(q['notes'].length, 5);
      expect(guideAnswerLabel(q['answer']),
          matches(RegExp(r'^공식 정답 [1-5]·[1-5]번$')));
    }
  });

  test('Driving illustrations require two of five choices', () async {
    final guide = (await loadExamGuides()).singleWhere(
      (g) => g['subject'] == '운전면허 학과시험 · 그림 문제',
    );
    final items = guide['items'] as List;
    expect(items.length, 85);
    for (final (i, q) in items.indexed) {
      expect(q['number'], 781 + i);
      expect(q['notes'].length, 5);
      expect(guideAnswerLabel(q['answer']),
          matches(RegExp(r'^공식 정답 [1-5]·[1-5]번$')));
    }
  });

  test('Police regular recruitment uses the confirmed key', () async {
    final guides = await loadExamGuides();
    final police = guides.where((g) => g['agency'] == '경찰청').toList();
    expect(police.any((g) => g['subject'] == '헌법'), isTrue);
    for (final guide in police) {
      expect(guide['answerPublished'], '2026-08-24');
      expect(guide['links'].last['url'], contains('QANdx=141042'));
      final count = guide['subject'] == '헌법' ? 20 : 40;
      expect(guide['items'].length + guide['pending'].length, count);
    }
  });

  test('Basic history uses four choices and its own paper', () async {
    final guides = await loadExamGuides();
    final basic = guides.where((g) => g['subject'] == '한국사 기본');
    expect(basic, isNotEmpty);
    for (final guide in basic) {
      final items = guide['items'] as List;
      expect(items.length, 50);
      expect(items.every((q) => q['notes'].length == 4), isTrue);
      final first = guide['exam'].contains('제77회');
      expect(guide['links'].first['url'], endsWith(first ? '/5274' : '/5279'));
      expect(items.first['answer'], first ? 3 : 4);
    }
  });

  test('Hann guides keep five choices and distinct paper links', () async {
    final guides = await loadExamGuides();
    for (final entry in {77: '5275', 78: '5277', 79: '5280'}.entries) {
      final guide = guides.singleWhere(
        (g) =>
            g['agency'] == '국사편찬위원회' &&
            g['exam'].contains('제${entry.key}회') &&
            g['subject'] == '한국사 심화',
      );
      final items = guide['items'] as List;
      expect(items.length, 50);
      expect(items.every((q) => q['notes'].length == 5), isTrue);
      final index = {77: 1, 78: 0, 79: 8}[entry.key]!;
      expect(guideAnswerLabel(items[index]['answer']), '공식 정답 5번');
      expect(guide['links'].first['url'], endsWith('/${entry.value}'));
    }
  });

  test(
    'shared navigation items use local numbering without altering the source',
    () async {
      final guides = (await loadExamGuides()).where(
        (g) => g['exam'].contains('해양경찰 3차'),
      );
      final nav = guides.singleWhere(
        (g) => g['subject'] == '항해학' && g['exam'].contains('해수산계고'),
      );
      final ship = guides.singleWhere((g) => g['subject'] == '선박일반');
      final items = nav['items'] as List;
      expect(items.map((q) => q['number']), List.generate(20, (i) => i + 1));
      expect(items.map((q) => q['answer']).join(), '43324211242341122312');
      expect(items[10]['summary'], ship['items'][5]['summary']);
      expect(ship['items'][5]['number'], 6);
      final key = items[14]['sources'].single;
      expect(nav['sources'][key], ship['sources']['ais']);
    },
  );
  test('guide assets include both ends of the shared fire paper', () async {
    final guides = await loadExamGuides();
    final items =
        guides.singleWhere((g) => g['subject'] == '소방학개론')['items'] as List;
    expect(items.length, 25);
    expect(items.first['answer'], 4);
    expect(items.last['answer'], 3);
  });

  test('fire law cross-references public paper numbers', () async {
    final guides = await loadExamGuides();
    final guide = guides.singleWhere((g) => g['subject'] == '소방관계법규');
    final mapping = guide['publicNumbers'] as List;
    expect(mapping.length, 25);
    expect(mapping[3], 5);
    expect(mapping.last, 38);
    expect(guide['items'][mapping.last - 1]['answer'], 2);
  });

  test('unverified emergency answers stay outside the guide', () async {
    final guides = await loadExamGuides();
    final guide = guides.singleWhere((g) => g['subject'] == '응급처치학개론');
    expect((guide['pending'] as List).map((q) => q['number']), [5, 16, 20, 30]);
    expect((guide['items'] as List).length, 36);
    expect(guide['items'].last['number'], 40);
  });

  test('postal guides keep separate answer columns', () async {
    final guides = await loadExamGuides();
    final postal = guides.where((g) => g['agency'] == '우정사업본부');
    expect(postal, isNotEmpty);
    for (final guide in postal) {
      expect(guide['booklet'], '가');
      expect(guide['items'].length + guide['pending'].length, 20);
    }
  });

  test('Seoul finance guide follows the confirmed A row', () async {
    final guides = await loadExamGuides();
    final guide = guides.singleWhere((g) => g['subject'] == '지방재정론');
    expect(guide['booklet'], 'A');
    expect(guide['items'].length, 20);
    expect(guide['items'].first['answer'], 3);
    expect(guide['items'].last['answer'], 1);
  });

  test(
    'graduate guides keep their final key order and official links',
    () async {
      final data = await loadExamGuides();
      final guides = data.where((g) => g['exam'].contains('고졸 경채'));
      expect(guides.map((g) => g['subject']), containsAll(['생물', '건축계획']));
      for (final guide in guides) {
        expect(guide['booklet'], 'A');
        expect(guide['links'][1]['url'], endsWith('pstId=6026'));
        final items = guide['items'] as List;
        final held = guide['pending'] as List;
        final numbers = [...items, ...held].map((q) => q['number']).toList();
        expect(numbers..sort(), List.generate(20, (i) => i + 1));
        for (final item in items) {
          expect(item['notes'], hasLength(4));
        }
      }
    },
  );

  test('coast guard rounds keep distinct keys and held questions', () async {
    final guides = await loadExamGuides();
    final coast = guides.where((g) => g['agency'] == '해양경찰청');
    final physics = coast.where((g) => g['subject'] == '물리');
    final june = physics.singleWhere((g) => g['exam'].contains('관제전송'));
    final october = physics.singleWhere((g) => g['exam'].contains('오염방제기관'));
    expect(june['items'].first['answer'], 3);
    expect(october['items'].first['answer'], 2);
    expect(june['links'].first['url'], endsWith('nttSn=69946'));
    expect(october['links'].first['url'], endsWith('nttSn=73231'));
    final chemistry = coast.singleWhere(
      (g) => g['subject'] == '화학' && g['exam'].contains('2차'),
    );
    expect(chemistry['items'].last['answer'], 4);
    final law = coast.singleWhere(
      (g) => g['subject'] == '형사법' && g['exam'].contains('해경학과'),
    );
    expect(law['pending'].single['number'], 8);
    expect(law['items'][7]['number'], 9);
  });

  test('coast guard security guides use their own answer rows', () async {
    final guides = await loadExamGuides();
    const keys = {
      '네트워크보안': '12423433224421433412',
      '정보시스템보안': '43414333442234233431',
    };
    for (final entry in keys.entries) {
      final guide = guides.singleWhere(
        (g) =>
            g['exam'] == '2026 해양경찰 2차 관제정보보호(9급)' && g['subject'] == entry.key,
      );
      final items = guide['items'] as List;
      expect(items.map((q) => q['number']), List.generate(20, (i) => i + 1));
      expect(items.map((q) => q['answer']).join(), entry.value);
      expect(guide['pending'], isEmpty);
      expect(guide['links'].first['url'], endsWith('nttSn=69946'));
    }
  });

  test('environmental engineering keeps the official numbering', () async {
    final guide = (await loadExamGuides()).singleWhere(
      (g) => g['exam'] == '2026 해양경찰 2차 오염방제환경(9급)' && g['subject'] == '환경공학개론',
    );
    const answers = '33421132142124132221';
    for (final q in guide['items']) {
      expect(q['answer'].toString(), answers[(q['number'] as int) - 1]);
    }
    expect(guide['items'].length + guide['pending'].length, 20);
    expect(guide['items'].last['number'], 20);
  });

  test('shared police guide shows every accepted choice', () async {
    final guide = (await loadExamGuides()).singleWhere(
      (g) => g['subject'] == '해양경찰학개론' && g['exam'] == '2026 해양경찰 2차 공채(순경)',
    );
    final items = guide['items'] as List;
    expect(items[2]['answer'], [3, 4]);
    expect(guideAnswerLabel(items[2]['answer']), '공식 정답 3번 또는 4번');
    expect(items[3]['answer'], [1, 2, 3, 4]);
    expect(guideAnswerLabel(items[3]['answer']), '공식 정답 1~4번 모두 인정');
    expect(guideAnswerLabel(items[4]['answer']), '공식 정답 3번');
  });

  testWidgets('pending answers require a tap and stay outside solutions', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final data = await tester.runAsync(loadExamGuides);
    final guide = data!.singleWhere((g) => g['subject'] == '응급처치학개론');
    await tester.pumpWidget(
      MaterialApp(home: ExamGuides(loader: () async => [guide])),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('서울시 7급'), findsOneWidget);
    expect(find.text('공식 문제지 답안지'), findsOneWidget);
    await tester.tap(find.text('응급처치학개론'));
    await tester.pumpAndSettle();
    final pending = find.text('5번 · 해설 검토 중');
    final reason = find.textContaining('공식 정답은 ②이다. 야간 착륙');
    expect(reason, findsNothing);
    await tester.ensureVisible(pending);
    await tester.tap(pending);
    await tester.pumpAndSettle();
    expect(reason, findsOneWidget);
    expect(find.textContaining('소변량의 체중 단위'), findsNothing);
    await tester.tap(pending);
    await tester.pumpAndSettle();
    expect(reason, findsNothing);
    expect(guide['items'].length, 36);
    expect(tester.takeException(), isNull);
  });

  testWidgets('solutions stay collapsed until selected', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final data = await tester.runAsync(loadExamGuides);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: ExamGuides(loader: () async => data!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('소방학개론').hitTestable(), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('소방학개론'));
    await tester.pumpAndSettle();
    expect(find.text('공식 정답 4번'), findsNothing);
    final first = find.textContaining('시보임용 기간');
    await tester.ensureVisible(first);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('공식 정답 4번'), findsOneWidget);
    expect(find.textContaining('감봉 기간은 포함시킨'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
