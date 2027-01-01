import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/hann_papers.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

class _Files extends HannFiles {
  _Files() : super(Directory.systemTemp);
  @override
  Future<bool> matches(File input, HannPaper paper) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<HannPaper> catalog;
  late QuestionBank bundled, bank;
  setUpAll(() async {
    bundled = await QuestionBank.load();
    catalog = await HannPaper.catalog();
    bank = await bundled.restoreHann(storage: _Files());
  });

  test(
    'official PDFs are optional and never collide with bundled packs',
    () async {
      expect(
        catalog.where((p) => !p.basic).map((p) => p.round),
        List.generate(23, (i) => 79 - i),
      );
      expect(
        catalog.where((p) => p.basic).map((p) => p.round),
        [79, 77, 75, 73, 71, 69, 67, 66, 64, 63, 61, 60, 58, 57],
      );
      expect(
        bank.questions.length,
        bundled.questions.length + catalog.length * 50,
      );
      expect(bank.byId.length, bank.questions.length);
      final original = bundled.questions.firstWhere(
        (q) => q.subject == 'hann-history',
      );
      await bank.ensureLoaded([original]);
      expect(original.body, isNotEmpty);
      for (final paper in catalog) {
        expect(bundled.hasHannPaper(paper), false);
        expect(bank.hasHannPaper(paper), true);
        final mock = bank.timedExams.singleWhere(
          (m) => m.questions.first.data['examId'] == paper.examId,
        );
        expect(mock.available, true, reason: paper.name);
        expect(mock.minutes, paper.basic ? 70 : 80);
        expect(
          mock.questions.fold<int>(0, (n, q) => n + (q.data['points'] as int)),
          100,
        );
        for (final (i, q) in mock.questions.indexed) {
          expect(q.data['number'], i + 1);
          expect(q.data['booklet'], isNull);
          expect(q.key.every((n) => n >= 0 && n < q.options.length), true);
          expect(q.options.length, paper.basic ? 4 : 5);
          expect(q.choiceNotes, hasLength(q.options.length));
          expect(q.explanation, isNotEmpty);
          expect(q.presentation.choices, isEmpty);
          expect(q.data['sourceUrl'], paper.source);
          expect(q.preview, isNot(contains(q.explanation)));
          for (final r in paper.regions(i + 1)) {
            expect(r[0], inInclusiveRange(1, 12));
            expect(r[1], inInclusiveRange(0, r[3] - 1));
            expect(r[2], inInclusiveRange(0, r[4] - 1));
            expect(r[3], lessThanOrEqualTo(1456));
            expect(r[4], lessThanOrEqualTo(2064));
          }
        }
      }
      expect(
        (await bank.restoreHann(storage: _Files())).questions,
        bank.questions,
      );
    },
  );

  test(
    'every paper grades all correct and blank, including corrected round 63',
    () async {
      for (final mock in bank.timedExams.where(
        (p) => p.questions.first.hannPaper != null,
      )) {
        final c = await StudyController.load(MemoryStorage(), bank);
        for (final all in [true, false]) {
          await c.startMock(mock);
          expect(c.activeMock!['durationMs'], mock.minutes * 60000);
          if (all) {
            await c.change((s) {
              s['mobileMock']['answers'] = {
                for (final q in mock.questions) q.id: q.key.first,
              };
            });
          }
          await c.finishMock();
          final result = c.mockHistory.last;
          final special =
              mock.questions.first.data['examId'] == 'hann-advanced-63';
          expect(
            result['score'],
            all
                ? 100
                : special
                ? 2
                : 0,
            reason: mock.title,
          );
          if (special) {
            expect(result['results']['hann-63-advanced-42']['correct'], true);
          }
          expect(
            validSyncValue('mock:${result['id']}', mockSummary(result)),
            true,
          );
        }
        expect(parseState(c.export())['mobileMockHistory'], hasLength(2));
      }
    },
  );

  test('new and old rounds mix without changing the score or level', () async {
    for (final basic in [false, true]) {
      final store = MemoryStorage();
      final c = await StudyController.load(store, bank);
      final profile = basic ? 'hann-basic' : 'hann-advanced';
      await c.configureExam(profile, ['hann']);
      expect(
        c.myPapers.every((p) => p.first.data['profileId'] == profile),
        true,
      );
      final mix = c.mixedExams.firstWhere((m) => m.latest.profile == profile);
      await c.startMixedMock(mix);
      final ids = c.activeMock!['ids'] as List;
      expect(ids.toSet(), hasLength(50));
      final rows = ids.map((id) => bank.byId[id]!);
      expect(rows.map((q) => q.data['examId']).toSet().length, greaterThan(1));
      expect(rows.map((q) => q.data['profileId']).toSet(), {profile});
      expect(rows.fold<int>(0, (n, q) => n + (q.data['points'] as int)), 100);
      await c.chooseMockAnswer(rows.first.key.first);
      await c.pauseMock();
      final restored = await StudyController.load(store, bank);
      expect(restored.activeMock!['ids'], ids);
      expect(restored.activeMock!['answers'][ids.first], rows.first.key.first);
    }
    expect([59, 60, 69, 70, 79, 80].map((n) => hannGrade(n, basic: true)), [
      '급수 기준 미달',
      '6급',
      '6급',
      '5급',
      '5급',
      '4급',
    ]);
  });

  test(
    'a 79th question with an answer survives removal and reattachment',
    () async {
      final memory = MemoryStorage();
      final c = await StudyController.load(memory, bank);
      final paper = c.bank.papers.firstWhere(
        (p) => p.first.id == 'hann-79-advanced-1',
      );
      await c.openPaper(paper);
      await c.answer(paper.first, 1, 'sure');
      expect(c.attempts.last['correct'], true);
      expect((await StudyController.load(memory, bundled)).canResume, false);
      final restored = await StudyController.load(memory, bank);
      expect(restored.canResume, true);
      expect(restored.session!['answers'][paper.first.id]['answer'], 1);
      expect(restored.usingHannPaper(catalog.first), true);
      expect(restored.export(), isNot(contains(catalog.first.sha)));
    },
  );

  test(
    'hash mismatch refuses same-size file and preserves installed PDF',
    () async {
      final temp = await Directory.systemTemp.createTemp('hann-test');
      addTearDown(() => temp.delete(recursive: true));
      final files = HannFiles(temp);
      final bytes = utf8.encode('sample PDF bytes');
      final paper = HannPaper({
        ...catalog.first.meta,
        'sha256': sha256.convert(bytes).toString(),
        'bytes': bytes.length,
      });
      final part = File('${temp.path}/test.part');
      await part.writeAsBytes(bytes);
      await files.accept(paper, part);
      await part.writeAsBytes(bytes.reversed.toList());
      await expectLater(
        files.accept(paper, part),
        throwsA(isA<HannFileError>()),
      );
      expect(await files.matches(files.file(paper), paper), true);
    },
  );

  testWidgets(
    'phone reader shows the right PDF regions including shared material',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final bridge =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      bridge.setMockMethodCallHandler(HannFiles.channel, (call) async {
        calls.add(call);
        return base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
        );
      });
      addTearDown(
        () => bridge.setMockMethodCallHandler(HannFiles.channel, null),
      );
      final c = await StudyController.load(MemoryStorage(), bank);
      final q = bank.byId['hann-66-advanced-31']!;
      await c.start([q]);
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      expect(calls.map((c) => c.method), ['render', 'render']);
      final paper = catalog.firstWhere((p) => p.round == 66 && !p.basic);
      expect(calls.map((c) => c.arguments['region']), paper.regions(31));
      expect(find.text(q.explanation), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
