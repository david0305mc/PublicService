import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, ExamGuideData> guides;
  setUpAll(() async {
    guides = {
      for (final g in await loadExamGuides())
        if (paperIds.contains(g['guideId'])) g['guideId'] as String: g,
    };
  });
  test('2026 final keys cover 476 distinct questions', () {
    expect(guides.length, 12);
    expect(guides.values.expand((g) => g['items'] as List).length, 476);
    for (final g in guides.values) {
      for (final q in g['items']) {
        expect(q['answer'], inInclusiveRange(1, q['notes'].length as int));
      }
    }
  });
  for (final id in paperIds) {
    testWidgets('$id supports grading and retry', (tester) async {
      final guide = guides[id]!;
      final items = guide['items'] as List;
      final q = items.first;
      await tester.pumpWidget(MaterialApp(home: PaperSheet(guide: guide)));
      expect(find.text('응답 0/${items.length}'), findsOneWidget);
      expect(find.text(q['topic']), findsNothing);
      await tester.tap(find.byKey(ValueKey("answer-1-${q['answer']}")));
      await tester.pumpAndSettle();
      await tester.tap(find.text('채점하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('제출'));
      await tester.pumpAndSettle();
      expect(find.textContaining('정답 1/${items.length}'), findsOneWidget);
      if (id.startsWith('hann')) {
        expect(find.textContaining('정답 1/50 · 1점'), findsOneWidget);
      }
      await tester.tap(find.text('1번 · 정답'));
      await tester.pumpAndSettle();
      expect(find.text(q['topic']), findsOneWidget);
      await tester.tap(find.text('오답만 보기'));
      await tester.pumpAndSettle();
      expect(find.text('1번 · 정답'), findsNothing);
      await tester.tap(find.text('다시 풀기'));
      await tester.pumpAndSettle();
      expect(find.text('응답 0/${items.length}'), findsOneWidget);
    });
  }
  testWidgets('public fire law uses the mapped order', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PaperSheet(guide: guides['firelaw']!, public: true)),
    );
    expect(find.text('응답 0/25'), findsOneWidget);
    expect(find.text('4번'), findsOneWidget);
    expect(find.byKey(const ValueKey('answer-4-1')), findsNothing);
    expect(find.byKey(const ValueKey('answer-5-1')), findsOneWidget);
  });
}
