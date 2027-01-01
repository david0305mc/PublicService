import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:gongbu_mobile/hann_papers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/driving_mock.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late DrivingPool pool;
  setUpAll(() async {
    bank = await QuestionBank.load();
    pool = await DrivingPool.load(bank);
  });

  test('Korean driving pool: approved answers, media positions, quotas and no repeats', () {
    expect(pool.items, hasLength(1122));
    for (final q in pool.items.values) {
      expect(q.key.toSet().length, q.key.length);
      expect(q.key.every((v) => v >= 1 && v <= q.choices.length), true);
      expect(q.choices.every((s) => s.trim().isNotEmpty), true);
      expect(q.correct(q.key.reversed.toList()), true);
      expect(q.correct([0]), false);
      if (q.key.length > 1) expect(q.correct([q.key.first]), false);
      if (q.kind == '동영상형') expect(q.scene, isNotEmpty);
      if (q.region case final r?) {
        expect(r[0], inInclusiveRange(193, 320));
        expect(r[1], inInclusiveRange(0, r[3] - 1));
        expect(r[2], inInclusiveRange(0, r[4] - 1));
        expect(r[3], lessThanOrEqualTo(1456));
        expect(r[4], lessThanOrEqualTo(2064));
      }
    }
    for (final pictures in [true, false]) {
      for (var seed = 0; seed < 100; seed++) {
        final ids = pool.draw(pictures: pictures, random: Random(seed));
        expect(ids.toSet(), hasLength(40));
        expect(ids, isNot(contains(738)));
        expect(ids, isNot(contains(994)));
        final questions = ids.map((id) => pool.items[id]!);
        expect(
          questions.where((q) => q.region != null).length,
          pictures ? 18 : 0,
        );
        expect(
          questions.where((q) => q.scene != null).length,
          pictures ? 1 : 0,
        );
        expect(
          questions.where((q) => q.key.length == 2).length,
          pictures ? (ids.contains(931) ? 18 : 17) : 6,
        );
      }
    }
  });
  test(
    'both answers survive pause, relaunch, backup and full submission',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      final now = DateTime(2027);
      final id = await c.startDriving(pool, pictures: true, now: now);
      final numbers = c.drivingRun(id)!['numbers'] as List;
      await c.drive(id, pool, DriveAction.flag, now: now);
      await c.drive(
        id,
        pool,
        DriveAction.pause,
        now: now.add(const Duration(seconds: 95)),
      );
      await c.drive(id, pool, DriveAction.answer, value: 1, now: now);
      expect(c.drivingRun(id)!['answers'], isEmpty);
      final d = await StudyController.load(storage, bank);
      expect(d.drivingRun(id)!['remainingMs'], 2305000);
      expect(d.drivingRun(id)!['flags'], [numbers.first]);
      final next = now.add(const Duration(days: 1));
      await d.drive(id, pool, DriveAction.resume, now: next);
      for (final (i, n) in numbers.indexed) {
        await d.drive(id, pool, DriveAction.move, value: i, now: next);
        for (final value in pool.items[n]!.key.reversed) {
          await d.drive(id, pool, DriveAction.answer, value: value, now: next);
        }
      }
      await d.drive(id, pool, DriveAction.submit, now: next);
      final run = parseState(d.export())['mobileDrivingRuns'][id];
      expect(run['right'], 40);
      expect(d.attempts, isEmpty);
      expect(d.mockHistory, isEmpty);
      expect(d.progress, isEmpty);
      final invalid = jsonDecode(d.export());
      invalid['mobileDrivingRuns'][id]['answers']['${numbers.first}'] = [1, 1];
      expect(() => parseState(jsonEncode(invalid)), throwsFormatException);
    },
  );
  test('deadline rejects the late tap and stores only one result', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final now = DateTime(2027);
    final id = await c.startDriving(pool, pictures: false, now: now);
    final n = c.drivingRun(id)!['numbers'].first;
    final late = now.add(const Duration(minutes: 40));
    await c.drive(
      id,
      pool,
      DriveAction.answer,
      value: pool.items[n]!.key.first,
      now: late,
    );
    await c.drive(id, pool, DriveAction.submit, now: late);
    final r = c.drivingRuns.single;
    expect(r['right'], 0);
    expect(r['answers'], isEmpty);
    expect(r['remainingMs'], 0);
    expect(r['finishedAt'], late.millisecondsSinceEpoch);
  });

  test('guest merge preserves both drafts and a submitted run supersedes its draft', () async {
    final a = await StudyController.load(MemoryStorage(), bank);
    final b = await StudyController.load(MemoryStorage(), bank);
    final id = await a.startDriving(pool, pictures: false);
    final other = await b.startDriving(pool, pictures: true);
    final drafts = mergeStudyRecords(a.state, b.state);
    expect(drafts['mobileDrivingRuns'].keys, unorderedEquals([id, other]));
    await a.drive(id, pool, DriveAction.submit);
    for (final m in [
      mergeStudyRecords(a.state, drafts),
      mergeStudyRecords(drafts, a.state),
    ]) {
      expect(m['mobileDrivingRuns'][id]['right'], 0);
      expect(m['mobileDrivingRuns'][other]['finishedAt'], isNull);
      expect(syncItems(m).keys.where((k) => k.contains('drive-')), isEmpty);
    }
  });
  testWidgets(
    'mixed practice only decodes verified images, including two-answer sign 931',
    (tester) async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final id = await c.startDriving(pool, pictures: true);
      await c.change((s) {
        final r = s['mobileDrivingRuns'][id];
        final ns = r['numbers'] as List;
        final i = ns.indexWhere((n) => pool.items[n]!.kind == '안전표지형');
        if (!ns.contains(931)) ns[i] = 931;
        r['index'] = ns.indexOf(931);
      });
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ExamFiles.channel, (call) async {
        calls.add(call);
        return base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
        );
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ExamFiles.channel, null),
      );
      for (final ready in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: DrivingRunPage(
              controller: c,
              id: id,
              pool: pool,
              hasPdf: ready,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (!ready) {
          expect(calls, isEmpty);
        } else {
          expect(calls.single.method, 'render');
          expect(calls.single.arguments['region'], pool.items[931]!.region);
          expect(calls.single.arguments['sha'], drivingDocument.sha);
          await tester.scrollUntilVisible(find.text("왼쪽 A · 오른쪽 B"), 220);
          await tester.pumpAndSettle();
          expect(find.text('왼쪽 A · 오른쪽 B'), findsOneWidget);
        }
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('text driving practice shows answers only on submission', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.reset);
    final c = await StudyController.load(MemoryStorage(), bank);
    await tester.pumpWidget(
      MaterialApp(
        home: DrivingMockLobby(controller: c, pool: pool),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('문장형 시작'));
    await tester.pumpAndSettle();
    final r = c.drivingRuns.single;
    final item = pool.items[r['numbers'].first]!;
    expect(find.text(item.explanation), findsNothing);
    await tester.tap(find.byTooltip('일시정지'));
    await tester.pumpAndSettle();
    expect(find.text(item.prompt), findsNothing);
    await tester.tap(find.text('연습 이어 풀기'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('연습 제출'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('연습 제출'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('제출'));
    await tester.pumpAndSettle();
    expect(find.text('0/40문항 정답'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
