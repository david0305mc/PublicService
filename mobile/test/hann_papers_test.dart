import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/hann_papers.dart';
import 'package:gongbu_mobile/hann_notes.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

class _Files extends HannFiles {
  _Files() : super(Directory.systemTemp);
  @override
  Future<bool> matches(File input, ExamDocument paper) async => true;
}

class _BatchFiles extends _Files {
  final gate = Completer<bool>();
  bool fail = false;
  final requested = <int>[];
  @override
  Future<bool> install(
    ExamDocument paper, {
    required bool pick,
    required void Function(double) progress,
  }) async {
    expect(pick, isFalse);
    expect(paper.imagesOnly, isFalse);
    requested.add((paper as HannPaper).round);
    progress(.6);
    if (fail) throw const HannFileError('연결 실패');
    return gate.future;
  }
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

  test('all 40 history sets work offline without the platform file bridge', () async {
    final offline = await bundled.withBundledHistory();
    expect(offline.hasBundledHistory, isTrue);
    expect(await offline.withBundledHistory(), same(offline));
    final history = offline.questions.where((q) => isHannProfile(q.data['profileId']));
    expect(history.length, 2000);
    expect(history.map((q) => q.id).toSet().length, 2000);
    expect(history.where((q) => q.data['profileId'] == 'hann-basic').length, 750);
    var prompts = 0, options = 0, illustrated = 0;
    final paths = <String>{};
    for (final q in history) {
      final old = bank.byId[q.id]!;
      expect(q.revision, old.revision);
      expect(q.data['points'], old.data['points']);
      final paper = q.hannPaper;
      if (paper == null) continue;
      final layout = q.hannLayout!;
      prompts++;
      expect(q.prompt, endsWith('?'));
      expect(q.body, htmlEscape.convert(q.prompt));
      if (layout.hasTiles) {
        illustrated += q.options.length;
      } else {
        options += q.options.length;
        expect(q.options, layout.words.skip(1).map(htmlEscape.convert));
        expect(q.data['text'], contains(layout.words.last));
      }
      for (final box in paper.regions(q.data['number'] as int)) {
        if (!paths.add(paper.assetPath(box))) continue;
        final bytes = await HannFiles.render(paper, box);
        expect(ascii.decode(bytes.sublist(8, 12)), 'WEBP');
      }
    }
    expect(prompts, 1900);
    expect(options, 8215);
    expect(illustrated, 535);
    expect(paths.length, 1908);
    final controller = await StudyController.load(MemoryStorage(), offline);
    await expectLater(controller.removeHannPaper(catalog.first, _Files()), throwsA(isA<HannFileError>()));
    expect(controller.bank.hasHannPaper(catalog.first), isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('bundled material and options use the same text as local papers', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1400);
    addTearDown(tester.view.reset);
    final offline = await tester.runAsync(() => bundled.withBundledHistory());
    final q = offline!.byId['hann-79-advanced-1']!;
    final c = await StudyController.load(MemoryStorage(), offline);
    await c.start([q]);
    await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
    await tester.pumpAndSettle();
    expect(find.text(q.prompt), findsOneWidget);
    expect(find.text(q.hannLayout!.words[1]), findsOneWidget);
    expect(find.byKey(ValueKey('${q.id}:material')), findsOneWidget);
    expect(find.text('공식 문제지 원문'), findsOneWidget);
    expect(find.text('인쇄된 문제와 보기 확인'), findsNothing);
  });

  const archive = String.fromEnvironment('HANN_ARCHIVE');
  test('cancelled local PDF picker leaves the bank intact and rejects unknown files', () async {
    final dir = await Directory.systemTemp.createTemp('hann-picker');
    addTearDown(() => dir.delete(recursive: true));
    final files = HannFiles(dir);
    final c = await StudyController.load(MemoryStorage(), bundled);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var cancel = true;
    messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
      expect(call.method, 'pickPdfs');
      final papers = call.arguments['papers'] as Map;
      expect(papers, hasLength(37));
      expect(papers.containsKey(catalog.last.sha), isFalse);
      if (cancel) return false;
      await File('${dir.path}/${catalog.first.sha}.batch')
          .writeAsString('truncated');
      return [catalog.first.sha, '../invalid', '', catalog.last.sha];
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
    );
    expect(
      await c.importHannPdfs(
        catalog,
        files,
        checked: (_, _) => fail('cancelled'),
      ),
      isNull,
    );
    expect(c.busy, isFalse);
    cancel = false;
    var checked = 0;
    final result = await c.importHannPdfs(
      catalog,
      files,
      checked: (n, count) {
        expect(count, 4);
        checked = n;
      },
    );
    expect(result!.skipped, 4);
    expect(result.added, isEmpty);
    expect(c.busy, isFalse);
    expect(checked, 4);
    expect(dir.listSync(), isEmpty);
    expect(c.bank.hasHannPaper(catalog.first), isFalse);
  });
  test('cold start clears only stale picker staging files', () async {
    final dir = await Directory.systemTemp.createTemp('hann-interrupted');
    addTearDown(() => dir.delete(recursive: true));
    final files = HannFiles(dir);
    final sha = catalog.first.sha;
    for (final name in [
      'selecting.part',
      '$sha.part',
      '$sha.batch',
      '$sha.pdf',
      'other.part',
    ]) {
      await File('${dir.path}/$name').writeAsString(name);
    }
    await files.clearInterruptedPicks(catalog);
    expect(
      dir.listSync().map((item) => item.uri.pathSegments.last),
      unorderedEquals(['$sha.pdf', 'other.part']),
    );
  });
  if (archive.isNotEmpty) {
    test('offline picker imports original PDFs in any order and salvages a mixed selection', () async {
      final dir = await Directory.systemTemp.createTemp('hann-batch');
      addTearDown(() => dir.delete(recursive: true));
      final files = HannFiles(dir);
      final c = await StudyController.load(MemoryStorage(), bundled);
      final selection = catalog.where((p) => p.basic && !p.imagesOnly).toList();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
        expect(call.method, 'pickPdfs');
        final expected = call.arguments['papers'] as Map;
        expect(expected, hasLength(14));
        for (final p in selection) {
          final path = p.round >= 77
              ? '../data/originals/hann/basic-${p.round}/questions.pdf'
              : '$archive/ps5-${p.source.split('/').last}-0.pdf';
          await File(path).copy('${dir.path}/${p.sha}.batch');
        }
        return [
          for (final p in selection.reversed) p.sha,
          selection.first.sha,
          catalog.firstWhere((p) => !p.basic).sha,
          '',
        ];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
      );
      var done = 0;
      final result = await c.importHannPdfs(
        selection,
        files,
        checked: (n, total) {
          expect(total, 17);
          done = n;
        },
      );
      expect(done, 17);
      expect(result!.skipped, 3);
      expect(result.added, hasLength(14));
      expect(selection.every(c.bank.hasHannPaper), isTrue);
      expect(dir.listSync(), hasLength(14));
      expect(
        c.bank.questions.where((q) => q.data['profileId'] == 'hann-basic'),
        hasLength(700),
      );
      expect(c.busy, isFalse);
      expect(
        await c.importHannPdfs(
          selection,
          files,
          checked: (_, _) => fail('already installed'),
        ),
        isNull,
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
    testWidgets(
      'practice JPG crops only the inline material, zoom keeps the source',
      (tester) async {
        final q = bank.byId['hann-55-basic-1']!;
        final paper = q.hannPaper!;
        final layout = q.hannLayout!;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final dir = (await tester.runAsync(() async {
          final d = await Directory.systemTemp.createTemp('hann-picture');
          await File('$archive/ps5-q55-3/01.jpg')
              .copy(HannFiles(d).file(paper).path);
          return d;
        }))!;
        addTearDown(() => dir.delete(recursive: true));
        messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
          expect(call.method, 'directory');
          return dir.path;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
        );
        final c = await StudyController.load(MemoryStorage(), bank);
        await c.start([q]);
        await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
        final crop = find.byKey(ValueKey('${q.id}:material'));
        final watch = Stopwatch()..start();
        while (crop.evaluate().isEmpty &&
            watch.elapsed < const Duration(seconds: 8)) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(find.text('(가) 시대의 생활 모습으로 옳은 것은?'), findsOneWidget);
      expect(find.text('가락바퀴를 이용하여 실을 뽑았다.'), findsOneWidget);
      expect(find.byKey(ValueKey('${q.id}:print')), findsOneWidget);
        expect(q.hannLayout!.lines, hasLength(5));
        final box = tester.widget<FractionallySizedBox>(crop);
        expect(
          box.heightFactor,
          paper.images.first[3] / (layout.end - layout.start),
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(crop);
        await tester.pumpAndSettle();
        await tester.tap(crop);
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(
          find.descendant(of: find.byType(InteractiveViewer), matching: crop),
          findsNothing,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
    test('restore archived originals and read all 50 practice images', () async {
      final dir = await Directory.systemTemp.createTemp('hann-real');
      addTearDown(() => dir.delete(recursive: true));
      final storage = HannFiles(dir);
      final imagePaper = catalog.singleWhere((p) => p.imagesOnly);
      for (final p in catalog.where((p) => !p.imagesOnly)) {
        final path = p.round >= 77
            ? '../data/originals/hann/${p.basic ? 'basic-' : ''}${p.round}/questions.pdf'
            : '$archive/ps5-${p.source.split('/').last}-0.pdf';
        await Link(storage.file(p).path).create(File(path).absolute.path);
      }
      final jpgs = [
        for (var i = 1; i <= 50; i++)
          await File('$archive/ps5-q55-3/${i.toString().padLeft(2, '0')}.jpg')
              .readAsBytes(),
      ];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
        if (call.method == 'directory') return dir.path;
        expect(call.method, 'pickImages');
        return jpgs.reversed.toList();
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
      );
      expect(
        await storage.install(imagePaper, pick: true, progress: (_) {}),
        true,
      );
      final timer = Stopwatch()..start();
      final restored = await bundled.restoreHann(storage: storage);
      timer.stop();
      // ignore: avoid_print
      print(
        'Restored ${catalog.length} papers in ${timer.elapsedMilliseconds} ms',
      );
      expect(restored.questions.length, bank.questions.length);
      for (final (i, jpg) in jpgs.indexed) {
        final data = await HannFiles.render(
          imagePaper,
          imagePaper.regions(i + 1).single,
        );
        expect(sha256.convert(data), sha256.convert(jpg));
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
  test('all offline history notes exactly match playable questions and references', () async {
    final notes = await HannNote.load(bundled);
    final questions = bank.questions
        .where((q) => q.official && isHannProfile(q.data['profileId']))
        .toList();
    bank.hold(questions);
    try {
      await bank.ensureLoaded(questions);
      final ids = questions.map((q) => q.id).toSet();
      var options = 0;
      for (final r in notes) {
        final id =
            'hann-${r.round}-${r.level == '기본' ? 'basic' : 'advanced'}-${r.number}';
        expect(ids.remove(id), isTrue, reason: id);
        final q = bank.byId[id]!;
        expect(
          r.answer,
          q.autoCredit ? '전원 정답' : q.key.map((v) => '${v + 1}번').join(' 또는 '),
          reason: id,
        );
        expect(r.points, q.data['points'], reason: id);
        expect(r.era, q.data['unit'], reason: id);
        expect(r.summary, q.explanation, reason: id);
        expect(r.notes, q.choiceNotes, reason: id);
        expect(r.references, q.hannReferences, reason: id);
        options += r.notes.length;
      }
      expect(ids, isEmpty);
      expect(options, 9250);
      for (final id in ['hann-58-advanced-23', 'hann-63-advanced-24']) {
        final q = bank.byId[id]!;
        expect(q.choiceNotes[4], contains('1607년'));
        expect(
          q.hannReferences.map((r) => r['url']),
          contains(contains('km_029_0040_0010_0010')),
        );
      }
    } finally {
      bank.release(questions);
    }
  });
  test('history search reads all 2000 explanations with or without any original paper', () async {
    for (final current in [bundled, bank]) {
      final notes = await HannNote.load(current);
      expect(notes, hasLength(2000));
      expect(notes.map((r) => r.title).toSet(), hasLength(2000));
      expect(notes.where((r) => r.level == '기본'), hasLength(750));
      expect(
        notes.where((r) => r.answer == '전원 정답').single.title,
        '제63회 심화 · 42번',
      );
      expect(
        notes.every((r) => r.notes.length == (r.level == '심화' ? 5 : 4)),
        isTrue,
      );
      expect(notes.fold<int>(0, (sum, r) => sum + r.points), 4000);
      expect(notes.first.title, '제81회 심화 · 1번');
      expect(notes.last.title, '제55회 기본 · 50번');
    }
  });
  testWidgets(
    'offline history notes search by number, option text and round without affecting study',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bundled);
      await tester.pumpWidget(
        MaterialApp(
          home: HannLibrary(controller: c, papers: catalog),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('한능검 해설 검색'));
      await tester.pump();
      Future<void> waitForNotes(String title) async {
        for (var i = 0; i < 150 && find.text(title).evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(find.text(title), findsOneWidget);
        await tester.pumpAndSettle();
      }

      await waitForNotes('해설 2000문항');
      final input = find.byType(TextField);
      await tester.enterText(input, '3번');
      await tester.pumpAndSettle();
      expect(find.text('해설 40문항'), findsOneWidget);
      await tester.enterText(input, '63회 심화 42번');
      await tester.pumpAndSettle();
      await tester.tap(find.text('제63회 심화 · 42번'));
      await tester.pumpAndSettle();
      expect(find.text('정답 · 전원 정답'), findsOneWidget);
      await tester.enterText(input, '영 락 대 왕');
      await tester.pumpAndSettle();
      expect(find.text('제77회 기본 · 3번'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final guide = find.text('정답·해설 보기').first;
      await tester.ensureVisible(guide);
      await tester.pumpAndSettle();
      await tester.tap(guide);
      await tester.pump();
      await waitForNotes('해설 50문항');
      expect(find.text('제79회 심화 · 1번'), findsOneWidget);
      expect(c.progress, isEmpty);
      expect(c.bank, bundled);
      expect(c.session, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'history era drill balances papers and uses only the requested progress',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('hann-advanced', ['hann']);
      expect(c.quickPool, hasLength(1249));
      expect(c.quickPool.any((q) => q.autoCredit), isFalse);
      HannPracticePool pool(
        HannPracticeFilter filter, {
        String profile = 'hann-advanced',
      }) => HannPracticePool(bank.questions, profile, filter, c);
      final all = pool(HannPracticeFilter.all);
      expect(all.count({}), 1249);
      final duplicates = HannPracticePool(
        [...bank.questions, ...bank.questions],
        'hann-advanced',
        HannPracticeFilter.all,
        c,
      );
      expect(duplicates.count({}), 1249);
      expect(
        duplicates.results.values.fold<int>(0, (sum, r) => sum + r.unseen),
        1249,
      );
      expect(
        duplicates.results.values.every((r) => r.accuracy == null),
        isTrue,
      );
      expect(
        pool(HannPracticeFilter.all, profile: 'hann-basic').count({}),
        750,
      );
      final sample = all.draw({'고려', '조선'}, 20, random: Random(0));
      expect(sample.where((q) => q.data['unit'] == '고려'), hasLength(10));
      expect(sample.where((q) => q.data['unit'] == '조선'), hasLength(10));
      for (final era in ['고려', '조선']) {
        expect(
          sample
              .where((q) => q.data['unit'] == era)
              .map((q) => q.data['examId'])
              .toSet(),
          hasLength(10),
        );
      }
      expect(all.draw({}, 2000).map((q) => q.id).toSet(), hasLength(1249));
      final q = sample.first;
      await c.star(q.id);
      expect(pool(HannPracticeFilter.saved).draw({}, 5).single.id, q.id);
      await c.start([q], mode: 'quick');
      await c.answer(q, (q.key.first + 1) % 5, 'unsure');
      expect(pool(HannPracticeFilter.wrong).draw({}, 5).single.id, q.id);
      expect(pool(HannPracticeFilter.newOnly).count({}), 1248);
      await c.start([q], mode: 'quick');
      await c.answer(q, q.key.first, 'sure');
      expect(pool(HannPracticeFilter.wrong).count({}), 0);
      final updated = pool(HannPracticeFilter.wrong).results[q.data['unit']]!;
      expect(updated.attempted, 1);
      expect(updated.wrong, 0);
      expect(updated.accuracy, 100);
      expect(
        bank.byId['hann-64-advanced-37']!.choiceNotes[1],
        contains('민족 협동 전선'),
      );
      expect(bank.byId['hann-64-advanced-37']!.choiceNotes[2], contains('부민관'));
      expect(bank.byId['hann-55-basic-16']!.data['unit'], '선사·고대');
      expect(bank.byId['hann-69-basic-34']!.data['unit'], '일제 강점기');
    },
  );

  testWidgets(
    'first exam setup can add basic history without choosing the advanced course first',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(340, 725);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bundled);
      ExamSelection? result;
      await tester.pumpWidget(
        MaterialApp(
          home: ExamPicker(
            controller: c,
            onPicked: (picked) async {
              result = picked;
            },
            onSkip: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> touch(String title, {bool loading = false}) async {
        final f = find.text(title).first;
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pump();
        if (loading) {
          await tester.pump(const Duration(milliseconds: 600));
        } else {
          await tester.pumpAndSettle();
        }
      }

      await touch('자격증');
      expect(find.text('한능검 기본'), findsNothing);
      await touch('한능검 기본 문제지 추가', loading: true);
      final page = find.byType(HannLibrary);
      expect(tester.widget<HannLibrary>(page).initialLevel, '기본');
      expect(tester.widget<HannLibrary>(page).setup, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(c.hasExam, isFalse);
      await touch('한능검 기본 문제지 추가', loading: true);
      final saved = catalog.firstWhere((p) => p.basic);
      await tester.runAsync(() async {
        final files = _BatchFiles()..gate.complete(true);
        await c.addHannPaper(saved, files, pick: false, progress: (_) {});
      });
      Navigator.pop<String>(tester.element(page), saved.profile);
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(c.hasExam, isFalse);
      expect(find.textContaining('한능검 기본 · 수록 1권 · 50문항'), findsOneWidget);
      await touch('이 시험으로 시작');
      expect(result!.trackId, 'hann-basic');
      expect(result!.sources, ['hann']);
      expect(c.activeMock, isNull);
      expect(c.session, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'setup library offers returning with the saved level instead of starting a practice run',
    (tester) async {
      final c = await StudyController.load(MemoryStorage(), bank);
      String? answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  answer = await Navigator.push<String>(
                    context,
                    MaterialPageRoute<String>(
                      builder: (_) => HannLibrary(
                        controller: c,
                        initialLevel: '기본',
                        papers: catalog,
                        setup: true,
                      ),
                    ),
                  );
                },
                child: const Text('선택'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('선택'));
      await tester.pumpAndSettle();
      expect(find.text('기출 풀기'), findsNothing);
      expect(find.text('모의고사'), findsNothing);
      await tester.tap(find.text('한능검 기본 선택').first);
      await tester.pumpAndSettle();
      expect(answer, 'hann-basic');
      expect(c.session, isNull);
      expect(c.activeMock, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'history progress retries only the missed era even when unseen filter is active',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bundled);
      await c.configureExam('hann-advanced', ['hann']);
      final sample = c.quickPool
          .where((q) => q.data['unit'] == '고려')
          .take(2)
          .toList();
      await c.start(sample, mode: 'quick');
      await c.answer(sample.first, (sample.first.key.first + 1) % 5, 'unsure');
      await c.next();
      await c.answer(sample.last, sample.last.key.first, 'sure');
      await c.next();
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      Future<void> tap(String name) async {
        final button = find.text(name);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await tap('시대별 연습');
      await tap('안 푼 문제');
      await tap('시대별 풀이 현황');
      expect(find.text('2/17문항 풀이 · 정답률 50%'), findsOneWidget);
      expect(find.text('고려 안 푼 문제 15개'), findsOneWidget);
      await tap('고려 오답 1개');
      expect(c.sessionQuestions.single.id, sample.first.id);
      expect(c.session!['mode'], 'quick');
      expect(c.activeMock, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'history kinds include the bundled papers and ignore automatic credits',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final counts = <int>[];
      for (final kind in HannLayout.kinds) {
        var count = 0;
        for (final profile in ['hann-basic', 'hann-advanced']) {
          final pool = HannPracticePool(
            bank.questions,
            profile,
            HannPracticeFilter.all,
            c,
            kind: kind,
          );
          final items = pool.draw({}, 2000);
          expect(items.length, pool.kinds[kind] ?? 0);
          expect(
            items.every(
              (q) => q.hannLayout == null || q.hannLayout!.kind == kind,
            ),
            isTrue,
          );
          count += items.length;
        }
        counts.add(count);
      }
      expect(counts, [1734, 116, 53, 30, 56, 10]);
    },
  );
  testWidgets(
    'history type and unseen filters can start a one-question timeline drill',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bundled);
      await c.configureExam('hann-advanced', ['hann']);
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      Future<void> tap(String name) async {
        final button = find.text(name);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await tap('시대별 연습');
      await tap('안 푼 문제');
      await tap('문제 유형 · 전체');
      await tap('연표 읽기 1');
      await tap('1문항 중 1문항 풀기');
      expect(c.sessionQuestions.single.id, 'hann-81-advanced-21');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('history home selects an era without starting a timed mock', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 740);
    addTearDown(tester.view.reset);
    final c = await StudyController.load(MemoryStorage(), bundled);
    await c.configureExam('hann-advanced', ['hann']);
    await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
    await tester.pumpAndSettle();
    Future<void> tap(String name) async {
      final button = find.text(name);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tap('시대별 연습');
    await tap('최근 오답');
    expect(find.textContaining('조건에 맞는 문항이 없습니다.'), findsOneWidget);
    await tap('안 푼 문제');
    await tap('고려 17');
    await tap('5문항');
    await tap('17문항 중 5문항 풀기');
    expect(c.sessionQuestions, hasLength(5));
    expect(c.sessionQuestions.every((q) => q.data['unit'] == '고려'), isTrue);
    expect(c.session!['mode'], 'quick');
    expect(c.activeMock, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'official PDFs are optional and never collide with bundled packs',
    () async {
      expect(
        catalog.where((p) => !p.basic).map((p) => p.round),
        List.generate(23, (i) => 79 - i),
      );
      expect(catalog.where((p) => p.basic).map((p) => p.round), [
        79,
        77,
        75,
        73,
        71,
        69,
        67,
        66,
        64,
        63,
        61,
        60,
        58,
        57,
        55,
      ]);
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
          final layout = q.hannLayout!;
          expect(q.preview, contains(paper.name));
          expect(layout.lines.length, q.options.length + 1);
          expect(q.presentation.choices, hasLength(layout.lines.length - 1));
          expect(q.data, isNot(contains('layout')));
          for (final piece in [
            ...layout.lines,
            if (layout.passage.isNotEmpty) layout.passage,
          ]) {
            expect(piece, isNotEmpty);
            for (final line in piece) {
              for (final width in [92.0, 214.0, 480.0]) {
                final cuts = HannLayout.breaks(line, width).toList();
                var x = line.first;
                for (final cut in cuts) {
                  if (cut <= x ||
                      cut > line[2] ||
                      cut != line[2] && !line.skip(4).contains(cut)) {
                    fail('${q.id}: $line $width');
                  }
                  x = cut;
                }
                if (x != line[2]) fail('Missing line ending for ${q.id}');
              }
            }
          }
          expect(q.data['sourceUrl'], paper.source);
          expect(q.preview, isNot(contains(q.explanation)));
          for (final r in paper.regions(i + 1)) {
            expect(r[0], inInclusiveRange(1, paper.imagesOnly ? 50 : 12));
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
          await c.setStatusOption(StatusOption.exclude, false);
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
            const id = 'hann-63-advanced-42';
            expect(result['results'][id]['correct'], true);
            expect(c.progress.containsKey(id), isFalse);
            expect(c.attempts.where((a) => a['questionId'] == id), isEmpty);
            expect(
              c.dueQuestions(now: DateTime.now().add(const Duration(days: 2))),
              hasLength(49),
            );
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

  testWidgets('corrected credit counts toward points only in era feedback', (
    tester,
  ) async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final mock = bank.timedExams.singleWhere(
      (e) => e.questions.first.data['examId'] == 'hann-advanced-63',
    );
    await c.setStatusOption(StatusOption.exclude, false);
    await c.startMock(mock);
    await c.finishMock();
    await tester.pumpWidget(
      MaterialApp(
        home: MockResultScreen(
          controller: c,
          result: Map<String, dynamic>.from(c.mockHistory.last),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.text('시대별 정답률');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.textContaining('전원 정답 1문항은'), findsOneWidget);
    expect(find.text('0/6'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('native history reader only sends hints for affected PDF pages', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <Map>[];
    messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
      calls.add(call.arguments as Map);
      return Uint8List.fromList([0]);
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
    );
    for (final id in [
      'hann-74-advanced-33',
      'hann-72-advanced-26',
      'hann-79-advanced-6',
    ]) {
      final q = bank.byId[id]!;
      final paper = q.hannPaper!;
      final region = paper.regions(q.data['number'] as int).last;
      await HannFiles.render(paper, region);
      expect(calls.last['sha'], paper.sha);
      expect(calls.last['region'], region);
    }
    expect(
      (calls[0]['appleRendering'] as List).every((e) => e.length == 2),
      isTrue,
    );
    expect(
      (calls[1]['appleRendering'] as List).every((e) => e.length == 1),
      isTrue,
    );
    expect(calls[2].containsKey('appleRendering'), isFalse);
  });

  test('JPG batches keep verified originals, report missing numbers and survive picker cancellation', () async {
    final folder = await Directory.systemTemp.createTemp('hann-chunks');
    addTearDown(() => folder.delete(recursive: true));
    final files = HannFiles(folder);
    final data = List.generate(50, (n) => Uint8List.fromList([n, 5, 2]));
    final paper = HannPaper({
      ...catalog.last.meta,
      'images': [
        for (final bytes in data)
          [sha256.convert(bytes).toString(), bytes.length, 10, 20],
      ],
      'bytes': 150,
      'bundleHash': sha256.convert(data.expand((v) => v).toList()).toString(),
    });
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Object selection = [data.first, data.first, Uint8List(1)];
    messenger.setMockMethodCallHandler(
      HannFiles.channel,
      (call) async => selection,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
    );
    Future<bool> pick() => files.install(paper, pick: true, progress: (_) {});
    expect(await pick(), isFalse);
    expect(files.missingImages(paper), hasLength(49));
    await expectLater(pick(), throwsA(isA<HannFileError>()));
    selection = false;
    expect(await pick(), isFalse);
    expect(files.missingImages(paper).first, 2);
    selection = data.skip(2).toList();
    expect(await pick(), isFalse);
    expect(files.missingImages(paper), [2]);
    expect(folder.listSync(), isEmpty);
    selection = [data[1]];
    expect(await pick(), isTrue);
    expect(await files.imageAt(paper, 2), data[1]);
    expect(files.missingImages(paper), hasLength(50));
  });
  test('practice images are reordered and verified before decoding', () async {
    final folder = await Directory.systemTemp.createTemp('hann-images');
    addTearDown(() => folder.delete(recursive: true));
    final files = HannFiles(folder);
    final data = List.generate(50, (n) => Uint8List.fromList([n, 5, 2]));
    final paper = HannPaper({
      ...catalog.singleWhere((p) => p.round == 55).meta,
      'images': [
        for (final bytes in data)
          [sha256.convert(bytes).toString(), bytes.length, 10, 20],
      ],
      'bytes': 150,
      'bundleHash': sha256.convert(data.expand((v) => v).toList()).toString(),
    });
    final part = File('${folder.path}/picked');
    await expectLater(
      files.collectImages(paper, [...data.take(49), data.first], part),
      throwsA(isA<HannFileError>()),
    );
    expect(await part.exists(), false);
    await files.collectImages(paper, data.reversed.toList(), part);
    await files.accept(paper, part);
    for (final i in [1, 26, 50]) {
      expect(await files.imageAt(paper, i), data[i - 1]);
    }
    await files.file(paper).writeAsBytes(List.filled(150, 0));
    await expectLater(files.imageAt(paper, 1), throwsA(isA<HannFileError>()));
  });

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

  test(
    'device restore isolates failed paper checks and skips missing files',
    () async {
      final dir = await Directory.systemTemp.createTemp('hann-native');
      addTearDown(() => dir.delete(recursive: true));
      final files = HannFiles(dir, native: true);
      for (final p in catalog.take(3)) {
        final file = await files.file(p).open(mode: FileMode.write);
        await file.truncate(p.size);
        await file.close();
      }
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final checked = <String>[];
      messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
        expect(call.method, 'verify');
        final hash = call.arguments['sha'] as String;
        checked.add(hash);
        if (hash == catalog[0].sha) throw PlatformException(code: 'missing');
        return hash == catalog[2].sha;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
      );
      final restored = await bundled.restoreHann(storage: files);
      expect(checked, catalog.take(3).map((p) => p.sha));
      expect(restored.questions.length, bundled.questions.length + 50);
      expect(restored.hasHannPaper(catalog[2]), true);
    },
  );
  test(
    'prioritised draws keep exact scores across both levels and all windows',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      for (final pool in c.mixedExams.where(
        (p) => isHannProfile(p.latest.profile),
      )) {
        final papers = pool.papers;
        expect(papers.first.questions.first.year, 2026);
        for (final window in MixWindow.values) {
          final scoped = pool.within(window);
          if (window != MixWindow.all) {
            expect(
              scoped.papers.last.questions.first.year,
              2027 - window.years,
            );
          }
          final chosen = scoped.papers.last.questions
              .where((q) => !q.autoCredit)
              .take(8)
              .toList();
          final progress = <String, dynamic>{
            for (final q in chosen) q.id: {'correct': false},
          };
          for (final focus in MixFocus.values) {
            for (var seed = 0; seed < 8; seed++) {
              final draw = scoped.draw(
                progress: progress,
                focus: focus,
                random: Random(seed),
              );
              expect(draw.map((q) => q.id).toSet(), hasLength(50));
              expect(draw.any((q) => q.autoCredit), false);
              expect(
                draw.map((q) => q.data['points']),
                unorderedEquals(
                  pool.latest.questions.map((q) => q.data['points']),
                ),
              );
              if (focus == MixFocus.wrong) expect(draw, containsAll(chosen));
              if (focus == MixFocus.unseen) {
                expect(draw.where(chosen.contains), isEmpty);
              }
            }
          }
        }
      }
    },
  );

  testWidgets(
    'open practice and bookmarks recover both missing levels without losing answers',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 900);
      addTearDown(tester.view.reset);
      final storage = MemoryStorage();
      final owner = await StudyController.load(storage, bank);
      await owner.configureExam('hann-basic', ['hann']);
      final questions = [
        for (final id in [
          'hann-79-basic-1',
          'hann-79-basic-2',
          'hann-69-advanced-5',
          'hann-57-basic-3',
        ])
          bank.byId[id]!,
      ];
      await owner.start(questions, label: '내 연습');
      await owner.answer(questions.first, questions.first.key.single, 'sure');
      await owner.next();
      for (final q in questions) {
        await owner.star(q.id);
      }
      final c = await StudyController.load(storage, bundled);
      expect(c.canResume, isFalse);
      expect(c.missingHannPapers(c.bookmarks), {
        '기본': [79, 57],
        '심화': [69],
      });
      expect(
        c.missingHannPapers([
          'hann-56-basic-1',
          'hann-60-advanced-0',
          'hann-79-basic-51',
          'other-69-advanced-1',
          null,
        ]),
        isEmpty,
      );
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      Future<void> touch(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      expect(find.text('이 기기에 없는 문제지 · 기본 79·57회'), findsOneWidget);
      expect(find.text('이 기기에 없는 문제지 · 심화 69회'), findsOneWidget);
      final add = find.text('기본 문제지 추가');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final view = tester.widget<HannLibrary>(find.byType(HannLibrary));
      expect(view.initialLevel, '기본');
      expect(view.priority, [79, 57]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await touch(find.byType(NavigationDestination).at(3));
      await touch(find.text('즐겨찾기 0 · 미저장 3회분'));
      expect(find.text('즐겨찾기가 비어 있어요'), findsNothing);
      expect(find.text('심화 문제지 추가'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        final files = _BatchFiles()..gate.complete(true);
        for (final p in questions.map((q) => q.hannPaper!).toSet()) {
          await c.addHannPaper(p, files, pick: false, progress: (_) {});
        }
      });
      expect(c.canResume, isTrue);
      expect(c.session!['index'], 1);
      expect(c.session!['answers'], owner.session!['answers']);
      expect(c.missingHannPapers(c.bookmarks), isEmpty);
      expect(c.examTrack!['id'], 'hann-basic');
      expect(c.sessionQuestions.map((q) => q.id), questions.map((q) => q.id));
      expect(c.usingHannPaper(questions.last.hannPaper!), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  void providePageImage() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      HannFiles.channel,
      (call) async => base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
      ),
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
    );
  }

  test('history reference links follow each original item across both note formats', () {
    final gaya = bank.byId['hann-79-basic-4']!;
    expect(gaya.key.single, 3);
    expect(gaya.choiceNotes[0], contains('대가야'));
    expect(gaya.hannReferences.single['url'], endsWith('/E0013970'));
    final timeline = bank.byId['hann-68-advanced-26']!;
    expect(timeline.choiceNotes[2], contains('1623년'));
    expect(timeline.choiceNotes[4], contains('1659년'));
    expect(
      timeline.hannReferences.map((r) => r['label']),
      containsAll(['한국민족문화대백과사전 · 기해예송', '한국민족문화대백과사전 · 인조반정']),
    );
    expect(bank.byId['hann-58-advanced-33']!.hannReferences, hasLength(3));
  });
  testWidgets(
    'history mock review keeps printed positions, flags, saved questions and sources',
    (tester) async {
      providePageImage();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      final mock = bank.timedExams.singleWhere(
        (e) => e.questions.first.data['examId'] == 'hann-advanced-63',
      );
      await c.setStatusOption(StatusOption.exclude, false);
      await c.startMock(mock);
      await c.moveMock(42);
      await c.flagMock();
      await c.chooseMockAnswer(1);
      await c.finishMock();
      final record = Map<String, dynamic>.from(c.mockHistory.last);
      final original = jsonEncode(record);
      await tester.pumpWidget(
        MaterialApp(
          home: MockResultScreen(controller: c, result: record),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> show(String label, {double delta = 200}) async {
        final f = find.text(label);
        if (f.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            f,
            delta,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label, {double delta = 200}) async {
        await show(label, delta: delta);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('오답 1');
      expect(find.text('미응답 48'), findsOneWidget);
      expect(find.text('1번 · 미응답'), findsNothing);
      await tap('시험 중 표시 1');
      await tap('43번 · 오답');
      await show('2번 · 내가 고른 오답');
      await show('국가기록원 · 진보당 사건');
      await tap('즐겨찾기 추가');
      expect(c.bookmarks, contains('hann-63-advanced-43'));
      await tap('즐겨찾기 1', delta: -250);
      await show('43번 · 오답');
      expect(jsonEncode(record), original);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'history explanation links stay hidden until grading and are tied to the right choice',
    (tester) async {
      providePageImage();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final q = bank.byId['hann-63-advanced-43']!;
      expect(q.key.single, 4);
      expect(q.choiceNotes[4], contains('1959년 7월 31일'));
      expect(
        bank.byId['hann-62-advanced-33']!.choiceNotes[2],
        contains('같은 해'),
      );
      final source = find.text('국가기록원 · 진보당 사건');
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.start([q]);
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      expect(source, findsNothing);
      await c.answer(q, 4, 'sure');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        source,
        190,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(source, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'paper practice uses official weight, differentiates percentage and grade, skips automatic credit',
    (tester) async {
      providePageImage();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(350, 750);
      addTearDown(tester.view.reset);
      for (final exam in [
        'hann-advanced-63',
        'hann-basic-79',
        'hann-advanced-81',
      ]) {
        final c = await StudyController.load(MemoryStorage(), bank);
        final paper = bank.papers.singleWhere(
          (p) => p.first.data['examId'] == exam,
        );
        final questions = paper.questions;
        final three = questions.firstWhere((q) => q.data['points'] == 3);
        await c.start(questions);
        for (final q in questions) {
          if (q.autoCredit) {
            await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
            await tester.pumpAndSettle();
            expect(find.textContaining('전원 정답 · 2점'), findsOneWidget);
            expect(find.text('채점하기'), findsNothing);
            expect(find.textContaining('포인트'), findsNothing);
            await tester.tap(find.text('다음 문제'));
            await tester.pumpAndSettle();
            expect(c.progress[q.id], isNull);
            expect(c.session!['index'], 42);
            await tester.pumpWidget(const SizedBox());
            continue;
          }
          final choice = q == three
              ? (q.key.first + 1) % q.options.length
              : q.key.first;
          await c.answer(q, choice, 'sure');
          if (q != questions.last) await c.next();
        }
        await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('학습 마치기'));
        await tester.pumpAndSettle();
        expect(find.text('97점'), findsOneWidget);
        expect(find.textContaining('정답률 98%'), findsOneWidget);
        expect(
          find.textContaining(
            exam.contains('basic') ? '4급 (연습 기준)' : '1급 (연습 기준)',
          ),
          findsOneWidget,
        );
        expect(find.text('시대별 정답률'), findsOneWidget);
        expect(c.paperStatus(paper), '완료');
        expect(c.paperDone(paper), exam.endsWith('-63') ? 49 : 50);
        expect(c.paperMistakes(paper), [three]);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
  testWidgets(
    'partial history drills show earned points with denominator and no grade',
    (tester) async {
      providePageImage();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(350, 750);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      final q = bank.byId['hann-79-basic-1']!;
      await c.start([q]);
      await c.answer(q, q.key.first, 'sure');
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('학습 마치기'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 1점'), findsOneWidget);
      expect(find.textContaining('연습 기준'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('backup identifies missing papers across levels and recovers the paused mock', () async {
    for (final basic in [true, false]) {
      final store = MemoryStorage();
      final c = await StudyController.load(store, bank);
      final mix = c.mixedExams.singleWhere(
        (p) => p.latest.profile == (basic ? 'hann-basic' : 'hann-advanced'),
      );
      await c.startMixedMock(mix);
      await c.pauseMock();
      final other = await StudyController.load(store, bundled);
      final ids = (other.activeMock!['ids'] as List).cast<String>();
      final missing = ids
          .map((id) => bank.byId[id]!.hannPaper?.round)
          .whereType<int>()
          .toSet();
      expect(missing, isNotEmpty);
      expect(other.validMock, false);
      expect(other.missingHannRounds(other.activeMock).toSet(), missing);
      final restored = await StudyController.load(store, bank);
      expect(restored.missingHannRounds(restored.activeMock), isEmpty);
      expect(restored.validMock, true);
      expect(restored.activeMock!['ids'], ids);
    }
  });

  testWidgets(
    'printed history answers reflow, select, and can be checked against the source',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <List<int>>[];
      messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
        calls.add((call.arguments['region'] as List).cast<int>());
        return base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
        );
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
      );
      final q = bank.byId['hann-79-advanced-1']!;
      final original = q.hannPaper!.regions(1).single;
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.start([q]);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Reader(controller: c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('(가) 시대의 생활 모습으로 옳은 것은?'), findsOneWidget);
      expect(find.text('가락바퀴를 이용하여 실을 뽑았다.'), findsOneWidget);
      expect(find.byKey(ValueKey('${q.id}:print')), findsOneWidget);
      expect(q.presentation.choices, hasLength(5));
      expect(q.hannLayout!.lines, hasLength(6));
      expect(calls.single, original);
      expect(find.byKey(ValueKey('${q.id}:material')), findsOneWidget);
      expect(find.byKey(ValueKey('${q.id}:option:1')), findsOneWidget);
      final toggle = find.text('인쇄된 문제와 보기 확인');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(calls.single, original);
      expect(find.text(q.explanation), findsNothing);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final option = find.byKey(const ValueKey('practice-option-1'));
      await tester.scrollUntilVisible(
        option,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        bank.byId['hann-79-advanced-6']!.presentation.choices,
        hasLength(5),
      );
      expect(bank.byId['hann-79-basic-16']!.presentation.choices, hasLength(4));
      final horizontal = bank.byId['hann-77-basic-2']!.hannLayout!.lines.skip(
        1,
      );
      expect(horizontal, hasLength(4));
      final offsets = horizontal.map((e) => e.first.first).toList();
      expect(offsets, orderedEquals([...offsets]..sort()));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'all nine classroom scenes retain the full illustration and selectable printed replies',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.reset);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        HannFiles.channel,
        (call) async => base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
        ),
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
      );
      final c = await StudyController.load(MemoryStorage(), bank);
      const items = {
        79: 16,
        77: 8,
        71: 18,
        69: 6,
        64: 25,
        63: 13,
        60: 20,
        58: 16,
        57: 13,
      };
      var lines = 0;
      for (final entry in items.entries) {
        final q = bank.byId['hann-${entry.key}-basic-${entry.value}']!;
        final rect = q.hannPaper!.regions(entry.value).single;
        expect(q.hannLayout!.end, rect[4] - rect[2]);
        expect(q.presentation.choices, hasLength(4));
        for (final block in q.hannLayout!.lines.skip(1)) {
          expect(block.length, inInclusiveRange(2, 4));
          lines += block.length;
        }
        await c.start([q]);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
              child: Reader(controller: c),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('${q.id}:material')), findsOneWidget);
        expect(find.text(q.explanation), findsNothing);
        final pick = find.byKey(ValueKey('practice-option-${q.key.single}'));
        await tester.scrollUntilVisible(
          pick,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('${q.id}:option:${q.key.single}')),
          findsOneWidget,
        );
        await tester.tap(pick);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
      expect(lines, 99);
    },
  );
  testWidgets(
    'reading reflows a passage at maximum size and keeps the original',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.reset);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        HannFiles.channel,
        (call) async => base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
        ),
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
      );
      final q = bank.byId['hann-79-advanced-7']!;
      expect(q.hannLayout!.passage, hasLength(7));
      expect(bank.byId['hann-78-advanced-23']!.hannLayout!.passage, isEmpty);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.setReaderSize(23);
      await c.start([q]);
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      final toggle = find.text('자료 크게 읽기');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('${q.id}:material')), findsOneWidget);
      expect(
        find
            .descendant(
              of: find.byKey(ValueKey('${q.id}:passage')),
              matching: find.byType(FractionallySizedBox),
            )
            .evaluate()
            .length,
        greaterThan(7),
      );
      expect(find.text(q.explanation), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('photo zoom leaves answer unchanged until a tile is selected', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      HannFiles.channel,
      (call) async => base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAMAAAADCAIAAADZSiLoAAAAE0lEQVR4nGP8//8/AxgwQSgUFgBUJAMDB977AAAAAABJRU5ErkJggg==',
      ),
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
    );
    final q = bank.byId['hann-79-advanced-6']!;
    expect(q.hannLayout!.hasTiles, isTrue);
    expect(bank.byId['hann-78-advanced-26']!.hannLayout!.wideTile(5), isTrue);
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.start([q]);
    await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
    await tester.pumpAndSettle();
    final zoom = find.byTooltip('2번 보기 확대');
    await tester.ensureVisible(zoom);
    await tester.pumpAndSettle();
    await tester.tap(zoom);
    await tester.pumpAndSettle();
    expect(find.text('2번 보기'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('practice-option-1'));
    bool picked() => tester
        .widget<Semantics>(
          find.ancestor(of: button, matching: find.byType(Semantics)).first,
        )
        .properties
        .selected!;
    expect(picked(), isFalse);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(picked(), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('manual history rounds draw and resume exactly those rounds', () async {
    for (final profile in ['hann-basic', 'hann-advanced']) {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam(profile, ['hann']);
      final pool = c.mixedExams.singleWhere((p) => p.latest.profile == profile);
      final pick = {57, 63, 77};
      expect(() => pool.restrict({57}), throwsStateError);
      expect(() => pool.restrict({56, 57}), throwsStateError);
      final selected = pool.restrict(pick);
      expect(selected.origins.toList(), [77, 63, 57]);
      expect(selected.selectedLabel, '77·63·57회');
      for (final focus in MixFocus.values) {
        await c.startMixedMock(pool, sources: pick, focus: focus);
        final m = c.activeMock!;
        final ids = (m['ids'] as List).cast<String>();
        expect(ids.toSet(), hasLength(50));
        expect(ids.map((s) => int.parse(s.split('-')[1])).toSet(), pick);
        expect(ids, isNot(contains('hann-63-advanced-42')));
        expect(
          ids.fold<int>(
            0,
            (tot, id) => tot + (bank.byId[id]!.data['points'] as int),
          ),
          100,
        );
        expect(m['title'], contains(selected.selectedLabel));
        await c.pauseMock();
        final restored = await StudyController.load(storage, bank);
        expect(restored.activeMock!['ids'], ids);
        expect(restored.activeMock!['paperId'], m['paperId']);
        await c.finishMock();
        expect(c.previousMock(c.mockHistory.last), isNull);
        final r = c.mockHistory.last;
        expect(validSyncValue('mock:${r['id']}', mockSummary(r)), isTrue);
      }
      await c.startMixedMock(pool, sources: {63, 77, 57});
      await c.finishMock();
      expect(
        c.previousMock(c.mockHistory.last)?['id'],
        c.mockHistory.first['id'],
      );
      await c.startMixedMock(pool, sources: {63, 77});
      await c.finishMock();
      expect(c.previousMock(c.mockHistory.last), isNull);
      expect(parseState(c.export())['mobileMockHistory'], hasLength(5));
    }
  });

  test('all 405 pairs can reproduce every era and point slot without automatic credits', () async {
    final rng = Random(20270101);
    var pairs = 0;
    for (final profile in ['hann-basic', 'hann-advanced']) {
      final store = MemoryStorage();
      final c = await StudyController.load(store, bank);
      await c.configureExam(profile, ['hann']);
      final pool = c.mixedExams.singleWhere((p) => p.latest.profile == profile);
      final options = pool.origins.toList();
      (String, int) slot(Question q) =>
          (q.data['unit'] as String, q.data['points'] as int);
      for (final (i, first) in options.indexed) {
        for (final second in options.skip(i + 1)) {
          pairs++;
          final selected = pool.restrict({first, second});
          final model = selected.latest.questions;
          final expected = model.map(slot).toList();
          final older = selected.papers.last;
          final progress = {
            for (final q in older.questions) q.id: {'correct': false},
          };
          for (final mode in MixFocus.values) {
            final draw = selected.draw(
              progress: progress,
              random: rng,
              focus: mode,
              matchEras: true,
            );
            expect(
              draw.map(slot),
              expected,
              reason: '$profile $first $second $mode',
            );
            expect(draw.map((q) => q.id).toSet(), hasLength(50));
            expect(draw.any((q) => q.autoCredit), isFalse);
            expect(
              draw.map((q) => q.data['examId']).toSet().difference({
                model.first.data['examId'],
                older.questions.first.data['examId'],
              }),
              isEmpty,
            );
            if (mode == MixFocus.even) {
              expect(draw.map((q) => q.data['examId']).toSet(), hasLength(2));
            } else {
              final wanted = mode == MixFocus.wrong ? older.questions : model;
              final firstTier = draw.where(wanted.contains).toSet();
              final remaining = wanted
                  .where((q) => !firstTier.contains(q) && !q.autoCredit)
                  .map(slot)
                  .toSet();
              expect(
                draw.where(
                  (q) => !firstTier.contains(q) && remaining.contains(slot(q)),
                ),
                isEmpty,
              );
            }
          }
        }
      }
      await c.startMixedMock(pool, matchEras: true, sources: pool.origins);
      final active = c.activeMock!;
      expect(active['paperId'], endsWith('::eras'));
      expect(active['title'], contains('${options.first}회 시대 구성'));
      await c.pauseMock();
      final restored = await StudyController.load(store, bank);
      expect(restored.activeMock!['ids'], active['ids']);
      await c.finishMock();
      final r = c.mockHistory.last;
      expect(validSyncValue('mock:${r['id']}', mockSummary(r)), isTrue);
      await c.startMixedMock(pool, sources: pool.origins);
      await c.finishMock();
      expect(c.previousMock(c.mockHistory.last), isNull);
      expect(parseState(c.export())['mobileMockHistory'], hasLength(2));
    }
    expect(pairs, 405);
  });
  testWidgets(
    'manual period picker refuses one round and excludes unpicked papers',
    (tester) async {
      providePageImage();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(340, 710);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam('hann-advanced', ['hann']);
      await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
      Future<void> press(String text) async {
        final finder = find.text(text).first;
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await press('랜덤 모의고사');
      await press('전체 · 고르게');
      await press('회차 직접 선택');
      await press('79회');
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '설정 적용'))
            .onPressed,
        isNull,
      );
      await press('69회');
      expect(find.text('안 푼 문제 100개 · 최근 오답 0개'), findsOneWidget);
      await press('설정 적용');
      expect(find.text('79·69회 · 고르게'), findsOneWidget);
      await press('79·69회 · 고르게');
      await press('기출 시대 구성 맞추기');
      expect(find.textContaining('제79회와 같은 순서'), findsOneWidget);
      await press('설정 적용');
      expect(find.text('79·69회 · 고르게 · 시대 구성'), findsOneWidget);
      await press('랜덤 시작');
      expect(c.activeMock!['title'], contains('79회 시대 구성'));
      expect(c.activeMock!['paperId'], endsWith('::eras'));
      final ids = (c.activeMock!['ids'] as List).cast<String>();
      expect(ids.map((id) => id.split('-')[1]).toSet(), {'79', '69'});
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'multi-paper selection excludes images, stops after current and resumes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final c = await StudyController.load(MemoryStorage(), bundled);
      final files = _BatchFiles();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: HannLibrary(
              controller: c,
              papers: catalog,
              initialLevel: '기본',
              files: files,
              priority: const [77, 73],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('여러 회차 받기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2회분 받기'), findsOneWidget);
      await tester.tap(find.text('전체 선택'));
      await tester.pumpAndSettle();
      expect(find.textContaining('14회분 받기'), findsOneWidget);
      await tester.tap(find.text('선택 해제'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('download-selected')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('최신 3회'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3회분 받기'), findsOneWidget);
      await tester.tap(find.text('이어 풀기에 필요'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('download-selected')));
      // AssetBundle loads use real IO even when the downloader is a fake.
      Future<void> waitForAttempt(int count) async {
        for (var i = 0; i < 150 && files.requested.length < count; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(files.requested, hasLength(count));
        await tester.pumpAndSettle();
      }

      await waitForAttempt(1);
      expect(files.requested, [77]);
      await tester.tap(find.text('이번 회차까지만'));
      await tester.pump();
      files.gate.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('저장 1 / 15회분'), findsOneWidget);
      expect(files.requested, [77]);
      expect(c.busy, isFalse);
      files.fail = true;
      await tester.tap(find.text('이어 받기'));
      await waitForAttempt(2);
      expect(files.requested, [77, 73]);
      expect(find.text('저장 1 / 15회분'), findsOneWidget);
      expect(find.text('이어 받기'), findsOneWidget);
      files.fail = false;
      await tester.tap(find.text('이어 받기'));
      await waitForAttempt(3);
      expect(files.requested, [77, 73, 73]);
      expect(find.text('저장 2 / 15회분'), findsOneWidget);
      expect(find.text('이어 받기'), findsNothing);
      expect(c.busy, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('library fits narrow screens and preserves cancellation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
    final c = await StudyController.load(MemoryStorage(), bundled);
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final dir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('hann-cancel'),
    );
    addTearDown(() => dir!.delete(recursive: true));
    messenger.setMockMethodCallHandler(HannFiles.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'directory') return dir!.path;
      return false;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(HannFiles.channel, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
          child: HannLibrary(controller: c, papers: catalog),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('제79회 심화'), findsOneWidget);
    await tester.tap(find.text('기본'));
    await tester.pumpAndSettle();
    expect(find.text('저장 0 / 15회분'), findsOneWidget);
    await tester.tap(find.text('기기에서 기본 PDF 여러 개 선택'));
    await tester.pump();
    for (var i = 0; i < 60 && c.busy; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(calls, ['directory', 'pickPdfs']);
    expect(c.busy, isFalse);
    expect(c.bank, bundled);
    calls.clear();
    await tester.scrollUntilVisible(
      find.text('내 JPG 선택'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 JPG 선택'));
    await tester.pump();
    for (var i = 0; i < 20 && c.busy; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(c.busy, false);
    expect(calls, ['directory', 'pickImages']);
    expect(c.bank, bundled);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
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
      expect(calls.map((c) => c.method), everyElement('render'));
      final paper = catalog.firstWhere((p) => p.round == 66 && !p.basic);
      final expected = paper.regions(31);
      expect(q.hannLayout!.hasMaterial, isFalse);
      expect(calls.map((c) => c.arguments['region']), expected);
      expect(find.text(q.explanation), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
