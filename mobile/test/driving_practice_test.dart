import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Submit both answers in either order, reset and grade one', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: DrivingQuestion(
          start: 0,
          items: [
            for (final key in [
              [1, 3],
              [2],
            ])
              {
                'number': 1,
                'page': 1,
                'kind': '문장형',
                'context': [],
                'prompt': '질문',
                'answers': key,
                'options': ['가', '나', '다', '라'],
                'points': 3,
                'explanation': '풀이',
              },
          ],
        ),
      ),
    );
    expect(find.text('풀이'), findsNothing);
    await t.tap(find.text('3. 다'));
    await t.pump();
    expect(
      t.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );
    await t.tap(find.text('1. 가'));
    await t.pump();
    await t.tap(find.text('정답 제출'));
    await t.pump();
    expect(find.text('3 / 3점'), findsOneWidget);
    await t.ensureVisible(find.text('다음 문제'));
    await t.tap(find.text('다음 문제'));
    await t.pumpAndSettle();
    expect(find.text('풀이'), findsNothing);
    await t.tap(find.text('1. 가'));
    await t.pump();
    await t.tap(find.text('정답 제출'));
    await t.pump();
    expect(find.text('0 / 3점'), findsOneWidget);
  });
  testWidgets(
    '738 compares both PDF keys and reveals the review only after submission',
    (t) async {
      final data = await t.runAsync(
        () => rootBundle.loadString('content/driving-extra.json'),
      );
      final q = (jsonDecode(data!) as List).cast<ExamGuideData>().singleWhere(
        (q) => q['number'] == 738,
      );
      await t.pumpWidget(
        MaterialApp(home: DrivingQuestion(items: [q], start: 0)),
      );
      expect(find.text('2개 선택'), findsOneWidget);
      expect(find.text('학습용 검토 의견'), findsNothing);
      for (final label in ['4. ', '2. ', '정답 제출']) {
        final target = find.textContaining(label);
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pump();
      }
      expect(find.text('공단 답과 일치 · 공단 답 2, 4'), findsOneWidget);
      await t.scrollUntilVisible(find.text('검토 근거 보기'), 150);
      expect(find.text('학습용 검토 의견'), findsOneWidget);
    },
  );
  testWidgets('Official scenes show the text and external link first', (
    t,
  ) async {
    final data = await t.runAsync(
      () => rootBundle.loadString('content/driving-extra.json'),
    );
    final items = (jsonDecode(data!) as List)
        .cast<ExamGuideData>()
        .where((q) => q['scene'] != null)
        .toList();
    expect(items.map((q) => q['number']), List.generate(35, (i) => 966 + i));
    await t.pumpWidget(
      MaterialApp(
        home: DrivingQuestion(items: items, start: 994 - 966),
      ),
    );
    expect(find.text('영상 상황 설명'), findsOneWidget);
    expect(find.text('공식 원본 동영상 보기'), findsOneWidget);
    expect(find.text('공식 해설'), findsNothing);
    expect(find.text('원문 확인 안내'), findsNothing);
    final choice = find.textContaining('3. 경운기');
    await t.ensureVisible(choice);
    await t.tap(choice);
    await t.pump();
    await t.ensureVisible(find.text('정답 제출'));
    await t.tap(find.text('정답 제출'));
    await t.pump();
    expect(find.text('원문 확인 안내'), findsOneWidget);
    await t.scrollUntilVisible(find.text('공식 해설'), 180);
    expect(find.text('공식 해설'), findsOneWidget);
  });
}
