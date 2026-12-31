import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:html/parser.dart' as html;
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });

  testWidgets(
    '2018 cobweb choices retain A B and relationship columns on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final q = bank.byId['realtor-29-stage1-A-07']!;
      final choicesHtml = q.options.join();
      final tables = html.parse(choicesHtml).querySelectorAll('table');
      expect(tables, hasLength(5));
      expect(tables.first.querySelectorAll('th,td').map((c) => c.text), [
        'A',
        'B',
        'A와 B의 관계',
        '수렴형',
        '순환형',
        '보완재',
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PaperHtml(q.body + choicesHtml)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('보완재', findRichText: true), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'realtor five source formula choices and exact case table render on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final q = bank.questions.firstWhere(
        (q) => q.id == 'realtor-37-stage1-33',
      );
      expect(q.options, hasLength(5));
      expect(
        html.parse(q.body).querySelectorAll('.paper-choices img'),
        hasLength(5),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(5));
      expect(tester.takeException(), isNull);
      final tableQuestion = bank.questions.firstWhere(
        (q) => q.id == 'realtor-37-stage1-40',
      );
      final table = html.parse(tableQuestion.body).querySelector('table')!;
      expect(table.querySelectorAll('td,th'), hasLength(15));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: PaperHtml(tableQuestion.body)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('600,000,000', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reviewed germination table keeps all cells on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final q = bank.questions.firstWhere(
      (q) => q.id == 'official-2024-national-crop-10',
    );
    final table = html.parse(q.body).querySelector('table')!;
    expect(table.querySelectorAll('tr').length, 2);
    expect(table.querySelectorAll('td,th').length, 18);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PaperHtml(q.body))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('85', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'all bundled formulae render with fractions, roots and underlines',
    (tester) async {
      final formulas = <String>{};
      for (final q in bank.questions) {
        for (final source in [q.body, ...q.options]) {
          for (final element in html.parse(source).querySelectorAll('math')) {
            expect(element.attributes['data-tex'], isNotEmpty, reason: q.id);
            formulas.add(element.attributes['data-tex']!);
          }
        }
      }
      expect(formulas.length, greaterThan(200));
      for (final symbol in [r'\mu', r'\beta']) {
        expect(
          formulas.any((tex) => tex.contains('\\hat{{$symbol }}')),
          isTrue,
        );
      }
      final errors = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  children: [
                    for (final tex in formulas)
                      Math.tex(
                        tex,
                        onErrorFallback: (error) {
                          errors.add('$tex: $error');
                          return const Text('error');
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'phone opens practice, renders civil diagram, grades and resumes',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.skipExamIntro();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.text('스마트 기출'), findsOneWidget);
      await tester.tap(find.text('기출문제'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('시험지 검색'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final q = bank.questions.firstWhere(
        (q) => q.id == 'official-2024-national-mechanics-01',
      );
      await c.start([q]);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => Reader(controller: c)));
      await tester.pumpAndSettle();
      expect(find.textContaining('공식 기출'), findsWidgets);
      expect(find.byType(Image), findsWidgets);
      expect(tester.takeException(), isNull);
      await c.answer(q, q.key.first, 'sure');
      await tester.pumpAndSettle();
      expect(c.attempts, hasLength(1));
      expect(tester.takeException(), isNull);
      nav.pop();
      await tester.pumpAndSettle();
      nav.push(MaterialPageRoute<void>(builder: (_) => Reader(controller: c)));
      await tester.pumpAndSettle();
      expect(c.session!['answers'][q.id]['correct'], isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('five-choice Hann paper and images render on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = await StudyController.load(MemoryStorage(), bank);
    final q = bank.questions.firstWhere((q) => q.subject == 'hann-history');
    await c.start([q]);
    await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
    await tester.pumpAndSettle();
    expect(q.options, hasLength(5));
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'source equation crops preserve inline height on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final source = bank.questions
          .expand((q) => [q.body, ...q.options])
          .firstWhere((s) => s.contains('height:'));
      final image = html
          .parse(source)
          .querySelectorAll('img')
          .firstWhere((e) => (e.attributes['style'] ?? '').contains('height:'));
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: PaperHtml(image.outerHtml))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      final size = tester.getSize(find.byType(Image));
      expect(size.width, lessThanOrEqualTo(280));
      expect(size.height, lessThanOrEqualTo(85));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'guest can study immediately and settings explain local storage without a login gate',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.skipExamIntro();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.text('게스트 · 기기 저장'), findsOneWidget);
      expect(find.text('내 시험 설정'), findsOneWidget);
      await tester.tap(find.text('마이페이지'));
      await tester.pumpAndSettle();
      expect(find.text('게스트로 학습 중'), findsOneWidget);
      expect(find.text('이 기기에만 저장 중'), findsOneWidget);
      expect(find.text('학습 요약'), findsOneWidget);
      expect(find.textContaining('백업'), findsNothing);
      await tester.ensureVisible(find.byTooltip('이전 달'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('이전 달'));
      await tester.pumpAndSettle();
      final prev = DateTime(DateTime.now().year, DateTime.now().month - 1);
      expect(find.text('${prev.year}년 ${prev.month}월'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
