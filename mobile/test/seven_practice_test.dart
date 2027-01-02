import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/exam_guides.dart';
import 'package:material_ui/material_ui.dart';

// Decode the real bundle before entering the widget test's fake clock.
class _Papers extends CachingAssetBundle {
  final data = <String, String>{};
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      data[key] ?? await rootBundle.loadString(key, cache: cache);
}

void main() {
  final bundle = _Papers();
  Widget app(Widget child) => DefaultAssetBundle(bundle: bundle, child: child);
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<ExamGuideData> catalog;
  setUpAll(() async {
    catalog = (await loadPaperCatalog())
        .where((g) => g['sevenKey'] != null)
        .toList();
    for (final key in catalog.map((g) => g['sevenKey']).toSet()) {
      final path = 'content/seven-reading/$key.json';
      bundle.data[path] = await rootBundle.loadString(path);
    }
  });

  test('모든 7급 문항은 기존 채점 번호와 같은 본문을 참조한다', () async {
    final keys = catalog.map((g) => g['sevenKey']).toSet();
    expect(keys, hasLength(20));
    int offline = 0, local = 0;
    for (final key in keys) {
      final sheet = jsonDecode(
        await rootBundle.loadString('content/seven-reading/$key.json'),
      );
      for (final guide in catalog.where((g) => g['sevenKey'] == key)) {
        expect(sheet['paperSha256'], guide['paperSha256']);
        expect(sheet['answerSha256'], guide['answerSha256']);
        final subject = sheet['subjects'][guide['subject']];
        final rows = subject['items'];
        for (final item in guide['items']) {
          final row = rows[item['number'] - 1];
          expect(row['page'], inInclusiveRange(1, subject['pages']));
          expect(row.containsKey('answer'), isFalse);
          if (guide['agency'] == '서울특별시') {
            expect(row.keys, unorderedEquals(['region', 'page']));
            local++;
          } else {
            expect(row['art'] != null || row['options'] != null, isTrue);
            if (row['options'] != null) {
              expect(row['options'], hasLength(guide['choices']));
            }
            offline++;
          }
        }
      }
    }
    expect(offline, 10983);
    expect(local, 2439);
  });

  Finder answer(int n, int i) => find.byKey(ValueKey('answer-$n-$i'));
  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('기출 보기 선택, 미응답, 채점, 원번호 오답 연습', (tester) async {
    final guide = catalog.firstWhere((g) => g['subject'] == '건축계획학');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        MaterialApp(
          home: Scaffold(body: PaperButtons(guide: guide)),
        ),
      ),
    );
    expect(find.text('답안지 작성'), findsOneWidget);
    await tap(tester, find.text('바로 풀기'));
    expect(find.textContaining('노인주거복지시설만'), findsOneWidget);
    expect(find.textContaining('공식 정답'), findsNothing);
    await tap(tester, answer(1, 4));
    await tap(tester, find.text('미응답 모아보기'));
    expect(find.textContaining('노인주거복지시설만'), findsNothing);
    await tap(tester, find.text('전체 답안 보기'));
    await tap(tester, find.text('채점하기'));
    await tap(tester, find.text('제출'));
    expect(find.text('정답 1/25'), findsOneWidget);
    await tap(tester, find.text('오답 다시 풀기'));
    expect(find.text('응답 0/24'), findsOneWidget);
    expect(find.textContaining('아동열람실에 대한 설명'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('도표가 있는 PSAT에서 자료 확대와 5번 답 선택', (tester) async {
    final guide = catalog.firstWhere((g) => g['subject'] == '자료해석');
    await tester.pumpWidget(
      app(MaterialApp(home: SevenPractice(guide: guide))),
    );
    await tester.pumpAndSettle();
    final image = find.byType(Image).first;
    await tap(tester, image);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, answer(1, 5));
    expect(find.text('응답 1/25'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('서울시 원본이 없을 때 PDF 안내를 표시한다', (tester) async {
    const channel = MethodChannel('kr.smartgichul.app/hann');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final guide = catalog.firstWhere((g) => g['agency'] == '서울특별시');
    await tester.pumpWidget(
      app(MaterialApp(home: SevenPractice(guide: guide))),
    );
    await tester.pumpAndSettle();
    expect(find.text('원본 PDF 선택'), findsOneWidget);
    expect(find.textContaining('.pdf'), findsOneWidget);
    expect(find.text('채점하기'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('실제 선지 해설은 채점한 뒤에만 펼칠 수 있다', (tester) async {
    final guide = catalog.firstWhere((g) => g['subject'] == '자료구조론');
    await tester.pumpWidget(
      app(MaterialApp(home: SevenPractice(guide: guide))),
    );
    await tester.pumpAndSettle();
    final item = guide['items'].first;
    expect(find.textContaining(item['topic']), findsNothing);
    await tap(tester, answer(1, 4));
    await tap(tester, find.text('채점하기'));
    await tap(tester, find.text('제출'));
    await tap(tester, find.textContaining(item['topic']));
    expect(find.text(item['summary']), findsOneWidget);
    for (final note in item['notes']) {
      expect(find.text(note), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
  test('해설 검토 중인 문항은 기존 최종 정답으로 채점한다', () {
    final guide = catalog.firstWhere((g) => g['subject'] == '데이터베이스론');
    final row = guide['items'][12];
    expect(row['answer'], 4);
    expect(row['reason'], isNotEmpty);
    expect(row['notes'], isNull);
    expect(guide['solutionCount'], 24);
  });
}
