import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<ExamGuideData> sheets;
  setUpAll(() async {
    sheets = await loadPaperCatalog();
  });
  test('historic rows preserve answer numbers, weights and exclusions', () {
    final old = sheets.where((g) => g['paperUrl'] != null);
    expect(old.length, 56);
    expect(old.expand((g) => g['items'] as List).length, 2399);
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
  test('all 2023 to 2025 history sheets include paginated explanations', () {
    final year = sheets.where(
      (g) =>
          ['2023', '2024', '2025'].contains(g['examDate'].substring(0, 4)) &&
          g['agency'] == '국사편찬위원회',
    );
    expect(year.length, 22);
    for (final sheet in year) {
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
}
