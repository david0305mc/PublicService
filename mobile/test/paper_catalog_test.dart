import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

/// Police exams that still had nine subjects of 20 questions.
const nineDates = {'2021-08-21', '2021-03-06', '2020-09-19', '2020-05-30'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<ExamGuideData> sheets;
  setUpAll(() async {
    sheets = await loadPaperCatalog();
  });
  testWidgets('서울시 답안지에서 미응답과 오답을 원번호로 다시 풀고 처음 결과로 돌아간다', (tester) async {
    final guide = sheets.singleWhere(
      (g) =>
          g['agency'] == '서울특별시' &&
          g['examDate'] == '2026-10-31' &&
          g['subject'] == '수의보건학',
    );
    final items = guide['items'] as List;
    final first = items.first['answer'] as int;
    final second = items[1]['answer'] as int;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: PaperSheet(guide: guide),
      ),
    );
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Finder answer(int n, int i) => find.byKey(ValueKey('answer-$n-$i'));
    await tap(answer(1, first));
    await tap(find.text('미응답 모아보기'));
    expect(answer(1, first), findsNothing);
    await tap(answer(2, second % 4 + 1));
    expect(find.text('2번'), findsOneWidget);
    await tap(find.text('전체 답안 보기'));
    expect(find.text('응답 2/20'), findsOneWidget);
    await tap(find.text('채점하기'));
    await tap(find.text('제출'));
    expect(find.text('정답 1/20'), findsOneWidget);
    await tap(find.text('오답만 보기'));
    await tap(find.text('오답 다시 풀기'));
    expect(find.text('응답 0/19'), findsOneWidget);
    expect(answer(1, first), findsNothing);
    expect(find.text(items[1]['topic']), findsNothing);
    expect(
      tester.widget<ChoiceChip>(answer(2, second % 4 + 1)).selected,
      isFalse,
    );
    await tap(answer(2, second));
    await tap(find.text('채점하기'));
    await tap(find.text('제출'));
    expect(find.text('정답 1/19'), findsOneWidget);
    expect(find.text('오답 다시 풀기'), findsNothing);
    await tap(find.text('2번 · 정답'));
    expect(find.text(items[1]['topic']), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('정답 1/20'), findsOneWidget);
    expect(find.text('2번 · 오답'), findsOneWidget);
    expect(find.text('전체 보기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('공채 원번호, 복수정답, 전원정답은 오답 연습에서도 유지한다', (tester) async {
    final guide = <String, dynamic>{
      'agency': '소방청',
      'exam': '시험',
      'subject': '소방',
      'publicNumbers': [2, 5, 8],
      'choices': 4,
      'pending': [],
      'items': [
        {'number': 2, 'answer': '*'},
        {
          'number': 5,
          'answer': [1, 3],
        },
        {'number': 8, 'answer': 4},
      ],
    };
    await tester.pumpWidget(
      MaterialApp(home: PaperSheet(guide: guide, public: true)),
    );
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('answer-5-3')));
    await tap(find.byKey(const ValueKey('answer-8-1')));
    await tap(find.text('채점하기'));
    expect(find.text('정답 2/3'), findsOneWidget);
    await tap(find.text('오답 다시 풀기'));
    expect(find.text('응답 0/1'), findsOneWidget);
    expect(find.text('3번'), findsOneWidget);
    await tap(find.byKey(const ValueKey('answer-8-4')));
    await tap(find.text('채점하기'));
    expect(find.text('정답 1/1'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('다시 풀기'));
    await tap(find.byKey(const ValueKey('answer-5-1')));
    await tap(find.byKey(const ValueKey('answer-8-4')));
    await tap(find.text('채점하기'));
    expect(find.text('정답 3/3'), findsOneWidget);
    expect(find.text('오답 다시 풀기'), findsNothing);
  });
  test('7급 연도별 답안지와 복수 정답 및 채점 제외 번호를 보존한다', () {
    final seven = sheets.where(
      (g) =>
          const {
            '국가직 7급',
            '지방직 7급',
            '서울특별시',
            '7급 PSAT',
          }.contains(g['agency']) &&
          !g['examDate'].startsWith('2026'),
    );
    expect(seven, hasLength(592));
    expect(seven.expand((g) => g['items'] as List), hasLength(13422));
    expect(
      seven.where(
        (g) =>
            g['examDate'] == '2025-09-20' &&
            const {'행정법', '행정학'}.contains(g['subject']),
      ),
      isEmpty,
    );
    final electric = seven.singleWhere(
      (g) => g['examDate'] == '2020-09-26' && g['subject'] == '전기기기',
    );
    expect(electric['items'][15]['answer'], [2, 3]);
    for (final (date, subject, number) in [
      ('2024-10-12', '통신이론', 11),
      ('2024-11-02', '토질역학', 10),
      ('2021-09-11', '건축구조학', 2),
    ]) {
      final g = seven.singleWhere(
        (g) => g['examDate'] == date && g['subject'] == subject,
      );
      expect(g['pending'].single['number'], number);
      expect(g['items'][number - 1]['number'], number + 1);
    }
  });
  test('historic rows preserve answer numbers, weights and exclusions', () {
    final old = sheets.where(
      (g) =>
          g['paperUrl'] != null &&
          !const {'서울특별시', '국가직 7급', '지방직 7급', '7급 PSAT'}.contains(g['agency']),
    );
    expect(old.length, 59 + nineDates.length * 9);
    expect(
      old.expand((g) => g['items'] as List).length,
      2529 + nineDates.length * 180,
    );
    for (final g in old) {
      final items = (g['items'] as List).cast<ExamGuideData>();
      if (g['agency'] == '국사편찬위원회') {
        expect(items.length, 50);
        expect(items.fold<int>(0, (v, q) => v + (q['points'] as int)), 100);
      }
      for (final q in items) {
        if (q['answer'] == '*') {
          expect(g['exam'], contains('제63회'));
          expect(q['number'], 42);
        } else if (q['answer'] is List) {
          expect(nineDates, contains(g['examDate']));
          expect(q['answer'], hasLength(2));
        } else {
          expect(q['answer'], inInclusiveRange(1, g['choices'] as int));
        }
      }
      if (g['pending'].isNotEmpty) {
        expect(g['subject'], '경찰학');
        expect(items[30]['number'], 32);
        expect(items.last['number'], 40);
      }
    }
  });
  test('nine-subject police papers carry notes for every choice', () {
    for (final date in nineDates) {
      final papers = sheets.where((g) => g['examDate'] == date).toList();
      expect(papers, hasLength(9));
      for (final paper in papers) {
        expect(paper['items'], hasLength(20));
        expect(paper['solutionCount'], 20);
        expect(paper['pending'], isEmpty);
        for (final q in paper['items']) {
          expect(q['notes'], hasLength(4));
          expect(q['summary'], startsWith("문제지 ${q['number']}번 · 시험 당시 기준"));
        }
      }
    }
  });
  testWidgets('any officially accepted answer is graded as correct', (
    tester,
  ) async {
    final sheet = sheets.firstWhere((g) => nineDates.contains(g['examDate']));
    final guide = {
      ...sheet,
      'items': [
        {
          ...sheet['items'][0] as ExamGuideData,
          'answer': [3, 4],
        },
      ],
    };
    for (final (pick, right) in [(3, 1), (4, 1), (1, 0)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: PaperSheet(key: ValueKey(pick), guide: guide),
        ),
      );
      await tester.tap(find.byKey(ValueKey('answer-1-$pick')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('채점하기'));
      await tester.pumpAndSettle();
      expect(find.text('정답 $right/1'), findsOneWidget);
      expect(find.text('내 답 $pick · 공식 정답 3번 또는 4번'), findsOneWidget);
    }
  });
  test('Seoul grade seven keeps all keys and links reviewed explanations', () {
    final seoul = sheets.where(
      (g) => g['agency'] == '서울특별시' && g['examDate'] == '2026-10-31',
    );
    expect(seoul.length, 47);
    expect(seoul.where((g) => g['guideId'] != null).single['subject'], '지방재정론');
    for (final g in seoul) {
      expect(g['items'], hasLength(20));
      expect(g['pending'], isEmpty);
    }
    const keys = {
      '지방재정론': '34234123223414413131',
      '소프트웨어공학': '12422144323131413324',
      '자료구조론': '21333424111442213232',
      '알고리즘': '12234313323144212441',
      '데이터베이스론': '42121213344342332412',
      '디지털공학': '34413422434421112322',
      '인공지능': '32131122432411434234',
      '통신이론': '41223114242324143342',
      '회로이론': '42331332414331241242',
      '전기자기학': '32432341431144323212',
      '자동제어': '43314122113424143422',
      '기계설계': '44113132313423241221',
      '기계공작법': '41242233121414332134',
      '경영학': '32334142143423241123',
      '경제학원론': '21134232441434124431',
      '회계학': '11232224144433243121',
      '건축계획학': '21224234424132144313',
      '건축구조학': '31224243132423311424',
      '건축시공학': '21241132333414423243',
      '응용역학': '13242322121342422134',
      '토질역학': '42111442133122243342',
      '수리수문학': '31412221211344334143',
      '지적학': '13421321113443342421',
      '지적측량학': '13322314242131423341',
      '지적전산학': '13142343124124134243',
      '환경계획': '42121441322431431322',
      '환경공학': '24233331241412442341',
      '생태학': '34134331324112221442',
      '화학개론': '12431142241331324342',
      '화공열역학': '44433312413124332412',
      '반응공학': '13423422134424112342',
      '전달현상': '22423123114141143342',
      '전기기기': '43124421341213222314',
      '정보보호론': '21413432212341441323',
      '조경학': '12323121312443343342',
      '조림학': '41142113332344322442',
      '임업경영학': '44313314142121323214',
      '지방자치론': '34212424421331143124',
      '지방세법': '44112224212333133243',
      '약물학': '22414324341413312423',
      '약전학': '22414341421132433413',
      '약제학': '34321341233124422113',
      '수의보건학': '14122231413342434321',
      '수의미생물학': '21224413441334314132',
      '수의병리학': '43124224322341413113',
      '수의약리학': '32134134221342434121',
      '수의전염병학': '13413132242223213434',
    };
    expect(seoul.map((g) => g['subject']), unorderedEquals(keys.keys));
    for (final guide in seoul) {
      final subject = guide['subject'] as String;
      final items = guide['items'] as List;
      expect(
        items.map((q) => q['answer']).join(),
        keys[subject],
        reason: subject,
      );
      final fromSheet = guide['guideId'] == null;
      if (fromSheet) {
        expect(guide['hasSolutions'], isTrue, reason: subject);
        expect(guide['solutionCount'], 20, reason: subject);
      }
      for (final (i, q) in items.indexed) {
        final where = '$subject ${i + 1}번';
        expect(q['number'], i + 1, reason: where);
        expect(q['summary'], isNotEmpty, reason: where);
        if (fromSheet) {
          expect(q['summary'], startsWith('문제지 '), reason: where);
        }
        expect(q['notes'], hasLength(4), reason: where);
        expect(q['notes'], everyElement(isNotEmpty), reason: where);
      }
    }
  });
  test('every history sheet includes located explanations', () {
    final history = sheets.where(
      (g) => g['paperUrl'] != null && g['agency'] == '국사편찬위원회',
    );
    expect(history.length, 33);
    for (final sheet in history) {
      expect(sheet['hasSolutions'], isTrue);
      for (final q in sheet['items']) {
        expect(q['summary'], startsWith('문제지 '));
        expect(q['summary'], contains("${q['points']}점"));
      }
    }
  });
  test('75th advanced and basic have separate solutions', () {
    final round = sheets.where((g) => g['exam'].contains('제75회'));
    expect(round.length, 2);
    for (final guide in round) {
      expect(guide['hasSolutions'], isTrue);
      expect(
        guide['items'][0]['topic'],
        guide['subject'] == '심화' ? '송국리 유적과 청동기' : '전곡리의 구석기 문화',
      );
      expect(guide['items'][49]['summary'], contains('12쪽'));
    }
  });
  test('the online 55th basic round shows question numbers, not pages', () {
    final sheet = sheets.singleWhere((g) => g['exam'].contains('제55회'));
    expect(sheet['examDate'], '2021-09-11');
    expect(sheet['subject'], '기본');
    expect(sheet['items'], hasLength(50));
    expect(sheet['items'][49]['summary'], startsWith('문제지 50번 · 2점\n'));
    for (final q in sheet['items']) {
      expect(q['notes'], hasLength(4));
    }
  });
  testWidgets('history solution opens only after submission', (tester) async {
    final sheet = sheets.singleWhere(
      (g) => g['exam'].contains('제76회') && g['subject'] == '심화',
    );
    expect(sheet['hasSolutions'], isTrue);
    await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: sheet)));
    expect(find.text('전곡리 주먹도끼'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('answer-1-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('채점하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1번 · 정답'));
    await tester.pumpAndSettle();
    expect(find.text('전곡리 주먹도끼'), findsOneWidget);
    expect(find.textContaining('문제지 1쪽 · 1점'), findsOneWidget);
  });
  testWidgets('choice notes stay hidden until grading on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final sheet = sheets.singleWhere(
      (g) => g['exam'].contains('제76회') && g['subject'] == '심화',
    );
    final notes = (sheet['items'][0]['notes'] as List).cast<String>();
    expect(notes, hasLength(5));
    await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: sheet)));
    for (final note in notes) {
      expect(find.text(note, skipOffstage: false), findsNothing);
    }
    await tester.tap(find.byKey(const ValueKey('answer-1-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('채점하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    expect(find.text(notes.first, skipOffstage: false), findsNothing);
    await tester.ensureVisible(find.text('1번 · 오답'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1번 · 오답'));
    await tester.pumpAndSettle();
    for (final (i, note) in notes.indexed) {
      final text = find.text(note);
      await tester.scrollUntilVisible(text, 100);
      await tester.pumpAndSettle();
      final box = tester.getRect(text);
      expect(
        box.left,
        greaterThan(tester.getRect(find.text('①②③④⑤'[i])).right),
      );
      expect(box.right, lessThanOrEqualTo(344));
      expect(box.width, greaterThan(230));
    }
    expect(tester.takeException(), isNull);
  });
  test('choice notes cover each reviewed basic paper in full', () {
    for (final sheet in sheets.where((g) => g['paperUrl'] != null)) {
      if (sheet['guideId'] != null || sheet['subject'] == '심화') continue;
      final notes = [for (final q in sheet['items']) q['notes'] as List?];
      if (sheet['sevenKey'] != null) {
        final reviewed = notes.whereType<List>().toList();
        expect(reviewed, hasLength(sheet['solutionCount']));
        expect(reviewed, everyElement(hasLength(sheet['choices'])));
        expect(sheet['hasSolutions'], reviewed.isNotEmpty);
      } else if (sheet['agency'] == '소방청') {
        expect(sheet['solutionCount'], 40);
        expect(notes, everyElement(hasLength(4)));
      } else if (sheet['subject'] == '기본' ||
          (sheet['agency'] == '서울특별시' && sheet['hasSolutions'] == true)) {
        expect(notes, everyElement(hasLength(4)));
      } else if (sheet['agency'] != '경찰청' || notes.first == null) {
        expect(notes, everyElement(isNull));
      } else {
        expect(notes, everyElement(hasLength(4)));
      }
    }
  });
  for (final subject in [
    '헌법',
    '소프트웨어공학',
    '자료구조론',
    '알고리즘',
    '데이터베이스론',
    '디지털공학',
    '인공지능',
    '통신이론',
    '회로이론',
    '전기자기학',
    '자동제어',
    '기계설계',
    '기계공작법',
    '경영학',
    '경제학원론',
    '회계학',
    '건축계획학',
    '건축구조학',
    '건축시공학',
    '응용역학',
    '토질역학',
    '수리수문학',
    '지적학',
    '지적측량학',
    '지적전산학',
    '환경계획',
    '환경공학',
    '생태학',
    '화학개론',
    '화공열역학',
    '반응공학',
    '전달현상',
    '전기기기',
    '정보보호론',
    '조경학',
    '조림학',
    '임업경영학',
    '지방자치론',
    '지방세법',
    '약물학',
    '약전학',
    '약제학',
    '수의보건학',
    '수의미생물학',
    '수의병리학',
    '수의약리학',
    '수의전염병학',
  ]) {
    testWidgets('$subject choice notes open after grading on a narrow phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final sheet = sheets.singleWhere(
        (g) =>
            g['subject'] == subject &&
            (subject == '헌법'
                ? '${g['paperUrl']}'.contains('140811')
                : g['agency'] == '서울특별시' && g['examDate'] == '2026-10-31'),
      );
      final first = sheet['items'][0];
      final notes = (first['notes'] as List).cast<String>();
      final wrong = first['answer'] == 1 ? 2 : 1;
      await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: sheet)));
      expect(find.text(notes.first, skipOffstage: false), findsNothing);
      await tester.tap(find.byKey(ValueKey('answer-1-$wrong')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('채점하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('제출'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('1번 · 오답'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1번 · 오답'));
      await tester.pumpAndSettle();
      for (final note in notes) {
        await tester.scrollUntilVisible(find.text(note), 100);
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text(note)).right, lessThanOrEqualTo(344));
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('history catalog lists advanced rounds newest first', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: PaperCatalog(papers: Future.value(sheets), agency: '국사편찬위원회'),
      ),
    );
    await tester.pumpAndSettle();
    List<int> rounds() => [
      for (final text in tester.widgetList<Text>(
        find.textContaining(RegExp(r'제\d+회 한국사능력검정시험')),
      ))
        int.parse(RegExp(r'제(\d+)회').firstMatch(text.data!)![1]!),
    ];
    expect(rounds(), [for (var n = 79; n >= 57; n--) n]);
    await tester.tap(find.widgetWithText(ChoiceChip, '기본'));
    await tester.pumpAndSettle();
    expect(rounds().first, 79);
    expect(rounds().length, 15);
    expect(rounds().last, 55);
    // Other agencies keep the year filter.
    await tester.tap(find.widgetWithText(ChoiceChip, '경찰'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, '2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'history answer sheets keep skipped numbers fixed and grade the whole paper',
    (tester) async {
      final history = sheets.where((g) => g['agency'] == '국사편찬위원회').toList();
      expect(history, hasLength(38));
      for (final sheet in history) {
        await tester.pumpWidget(
          MaterialApp(
            home: PaperSheet(key: ObjectKey(sheet), guide: sheet),
          ),
        );
        await tester.pumpAndSettle();
        final items = sheet['items'] as List;
        Finder answer(int n) =>
            find.byKey(ValueKey('answer-$n-${items[n - 1]["answer"]}'));
        Future<void> touch(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await touch(answer(1));
        await touch(find.text('미응답 모아보기'));
        expect(answer(1), findsNothing);
        await touch(answer(2));
        expect(tester.widget<ChoiceChip>(answer(2)).selected, isTrue);
        await touch(find.text('전체 답안 보기'));
        expect(tester.widget<ChoiceChip>(answer(1)).selected, isTrue);
        expect(tester.widget<ChoiceChip>(answer(2)).selected, isTrue);
        await touch(find.text('채점하기'));
        final credit = sheet['autoCredit'] == true ? 1 : 0;
        expect(find.text('미응답 ${48 - credit}문항'), findsOneWidget);
        await touch(find.text('제출'));
        expect(find.text('급수 기준 미달'), findsOneWidget);
        expect(find.textContaining('정답 ${2 + credit}/50'), findsOneWidget);
        final report = tester.widget<HannEraReport>(find.byType(HannEraReport));
        expect(report.credits, credit);
        final groups = report.groups.values.expand((g) => g);
        expect(groups, hasLength(50 - credit));
        expect(groups.where((v) => v), hasLength(2));
        expect(find.text('시대별 정답률'), findsOneWidget);
        await touch(find.text('다시 풀기'));
        expect(find.text('미응답 모아보기'), findsNothing);
        expect(find.byType(HannEraReport), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'the basic and advanced sheets use different grades at the same score',
    (tester) async {
      for (final basic in [true, false]) {
        final sheet = sheets.singleWhere(
          (g) => g['guideId'] == (basic ? 'hannbasic79' : 'hann79'),
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(340, 720);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: PaperSheet(key: ObjectKey(sheet), guide: sheet),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('공식 문제지'), findsOneWidget);
        for (final item in sheet['items']) {
          final f = find.byKey(
            ValueKey('answer-${item["number"]}-${item["answer"]}'),
          );
          await tester.scrollUntilVisible(
            f,
            160,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(find.text('응답 50/50'), findsOneWidget);
        expect(find.text('미응답 모아보기'), findsNothing);
        await tester.tap(find.text('채점하기'));
        await tester.pumpAndSettle();
        expect(find.text('정답 50/50 · 100점'), findsOneWidget);
        expect(find.text(basic ? '예상 4급' : '예상 1급'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('history credit applies even when left blank', (tester) async {
    final sheet = sheets.singleWhere(
      (g) => g['exam'].contains('제63회') && g['subject'] == '심화',
    );
    await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: sheet)));
    expect(find.text('응답 0/49'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('answer-1-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('채점하기'));
    await tester.pumpAndSettle();
    expect(find.text('미응답 48문항'), findsOneWidget);
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    expect(find.text('정답 1/50 · 2점'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('42번 · 전원 정답'), 440);
    await tester.pumpAndSettle();
    expect(find.textContaining('선택 여부와 관계없이 모두 2점'), findsOneWidget);
  });
  test('reformatted police papers identify the reading copy', () {
    final paper = sheets.singleWhere(
      (g) =>
          g['paperUrl'].toString().contains('QANdx=140237&') &&
          g['subject'] == '헌법',
    );
    expect(paper['solutionCount'], 20);
    expect(paper['readingCopyUrl'], 'https://www.notebase.kr/past-exams/15302');
    expect(paper['items'].first['summary'], startsWith('열람본 1쪽 · 시험 당시 기준'));
  });

  testWidgets('police notes use subject and number without history weights', (
    tester,
  ) async {
    const dates = {
      '2025-08-30',
      '2025-03-15',
      '2024-08-17',
      '2024-03-16',
      '2023-08-19',
      '2023-03-25',
      '2022-08-20',
      '2022-03-26',
    };
    final papers = sheets.where((g) => dates.contains(g['examDate']));
    expect(papers.length, dates.length * 3);
    final sheet = papers.singleWhere(
      (g) => g['examDate'] == '2025-08-30' && g['subject'] == '헌법',
    );
    const counts = {'헌법': 20, '형사법': 40, '경찰학': 40};
    for (final paper in papers) {
      final excluded =
          paper['examDate'] == '2022-08-20' && paper['subject'] == '경찰학';
      final expected = excluded ? 39 : counts[paper['subject']]!;
      expect(paper['solutionCount'], expected);
      expect(paper['items'], hasLength(expected));
      if (excluded) {
        expect(paper['pending'], [
          {'number': 31},
        ]);
        expect(paper['items'][30]['number'], 32);
        expect(paper['items'][30]['answer'], 2);
      }
      for (final item in paper['items']) {
        expect(item['points'], isNull);
        expect(item['summary'], contains('시험 당시 기준'));
        expect(item['sources'], isNotEmpty);
        for (final id in item['sources']) {
          expect(paper['sources'][id]['url'], startsWith('https://'));
        }
      }
    }
    await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: sheet)));
    expect(find.text('농지 소작 금지의 연혁'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('answer-1-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('채점하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1번 · 정답'));
    await tester.pumpAndSettle();
    expect(find.text('농지 소작 금지의 연혁'), findsOneWidget);
    expect(find.text('1980년 헌법 제122조'), findsOneWidget);
  });

  testWidgets(
    'Seoul subject search opens the matching sheet and resets on agency change',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          home: PaperCatalog(agency: '서울특별시', papers: Future.value(sheets)),
        ),
      );
      await tester.pumpAndSettle();
      final search = find.byType(TextField);
      await tester.ensureVisible(search);
      expect(find.text('전체 47과목'), findsOneWidget);
      await tester.enterText(search, '수의');
      await tester.pumpAndSettle();
      expect(find.text('전체 47과목 중 5과목'), findsOneWidget);
      await tester.enterText(search, '수의 약리');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('전체 47과목 중 1과목'), findsOneWidget);
      expect(find.text('수의약리학 · 20문항'), findsOneWidget);
      final open = find.text('답안지 작성');
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.text('수의약리학 답안지'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('전체 47과목 중 1과목'), findsOneWidget);
      await tester.enterText(search, '없는과목');
      await tester.pumpAndSettle();
      expect(find.textContaining('일치하는 과목이 없습니다'), findsOneWidget);
      expect(open, findsNothing);
      await tester.tap(find.byTooltip('검색어 지우기'));
      await tester.pumpAndSettle();
      expect(find.text('전체 47과목'), findsOneWidget);
      await tester.enterText(search, '지방재정');
      await tester.pumpAndSettle();
      expect(find.text('지방재정론 · 20문항'), findsOneWidget);
      for (final agency in ['경찰', '서울시 7급']) {
        final chip = find.widgetWithText(ChoiceChip, agency);
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        await tester.tap(chip);
        await tester.pumpAndSettle();
        if (agency == '경찰') expect(search, findsNothing);
      }
      expect(find.text('전체 47과목'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('catalog switches years and opens police sheet', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PaperCatalog(papers: Future.value(sheets))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('2025년 제2차 순경 공채'), findsWidgets);
    await tester.tap(find.text('답안지 작성').first);
    await tester.pumpAndSettle();
    expect(find.text('헌법 답안지'), findsOneWidget);
    expect(find.text('응답 0/20'), findsOneWidget);
  });

  testWidgets(
    'catalog keeps the year when available and otherwise selects the latest',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: PaperCatalog(papers: Future.value(sheets))),
      );
      await tester.pumpAndSettle();
      for (final (label, exam) in [
        ('계리직', '2026 우정9급(계리) 가책형'),
        ('기상직', '2026 기상직 7급 공채 제2차 나책형'),
        ('고졸 경채', '2026 지방직 9급 고졸 경채 A책형'),
        ('소방', '2026 소방'),
        ('서울시 7급', '2023년 제2회 서울시 7급 B책형'),
        ('국가직 7급', '2023년 국가직 7급 2차 가책형'),
        ('지방직 7급', '2023년 지방직 7급 B책형'),
        ('7급 PSAT', '2023년 국가직 7급 1차 PSAT 인책형'),
      ]) {
        await tester.tap(find.widgetWithText(ChoiceChip, '경찰'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2023'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.textContaining(exam), findsWidgets);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
