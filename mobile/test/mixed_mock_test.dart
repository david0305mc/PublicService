import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });

  test('mixed papers keep subjects, origin, weights and saved order', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final pools = c.mixedExams;
    expect(
      pools.map((e) => e.latest.profile),
      unorderedEquals([
        'hann-advanced',
        'realtor-stage1',
        'realtor-stage2',
        'realtor-stage2',
      ]),
    );
    for (final pool in pools) {
      await c.startMixedMock(pool);
      final ids = c.activeMock!['ids'] as List;
      final rows = ids.map((id) => bank.byId[id]!).toList();
      expect(ids.toSet(), hasLength(pool.latest.expected));
      expect(
        rows.map((q) => q.subject),
        pool.latest.questions.map((q) => q.subject),
      );
      expect(rows.map((q) => q.data['examId']).toSet().length, greaterThan(1));
      if (pool.latest.profile != 'hann-advanced') {
        expect(rows.map((q) => q.year).toSet().length, greaterThan(1));
      }
      await c.chooseMockAnswer(rows.first.key.first);
      await c.pauseMock();
      final restored = await StudyController.load(storage, bank);
      expect(restored.activeMock!['ids'], ids);
      expect(restored.activeMock!['answers'][ids.first], rows.first.key.first);
      await c.change((s) {
        s['mobileMock']['answers'] = {for (final q in rows) q.id: q.key.first};
      });
      await c.finishMock();
      expect(c.mockHistory.last['score'], 100);
      expect(parseState(c.export())['mobileMockHistory'].last['ids'], ids);
    }
  });
  testWidgets('random start respects track, authority and history switch', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('general-admin-9', ['national']);
    await c.setSkipsHistory(true);
    await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
    await tester.tap(find.text('랜덤 모의고사'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('랜덤 시작').first);
    await tester.tap(find.text('랜덤 시작').first);
    await tester.pumpAndSettle();
    expect(find.text('모의고사 · 1/80'), findsOneWidget);
    final m = c.activeMock!;
    expect(m['durationMs'], 90 * 60000);
    final rows = (m['ids'] as List).map((id) => bank.byId[id]!);
    expect(rows.map((q) => q.data['examType']).toSet(), {'national'});
    expect(rows.map((q) => q.subject), isNot(contains('history')));
    expect(rows.map((q) => q.year).toSet().length, greaterThan(1));
    await tester.pumpWidget(const SizedBox());
  });
}
