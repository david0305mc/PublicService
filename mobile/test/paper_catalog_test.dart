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
  testWidgets('history credit applies even when left blank', (tester) async {
    final sheet = sheets.singleWhere(
      (g) => g['exam'].contains('제63회') && g['subject'] == '심화',
    );
    await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: sheet)));
    await tester.tap(find.byKey(const ValueKey('answer-1-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('채점하기'));
    await tester.pumpAndSettle();
    expect(find.text('미응답 48문항'), findsOneWidget);
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    expect(find.text('정답 1/50 · 2점'), findsOneWidget);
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
