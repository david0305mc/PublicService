import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:material_ui/material_ui.dart';

import 'study_test.dart' show MemoryStorage;

/// Real generated files, with every read counted and optionally held or failed.
class _Files extends CachingAssetBundle {
  final reads = <String>[];
  bool fail = false;
  Completer<void>? gate;
  List<String> get packs => reads.where((p) => p.contains('/packs/')).toList();
  @override
  Future<ByteData> load(String key) async {
    reads.add(key);
    if (gate != null) await gate!.future;
    if (fail) throw StateError('unreadable $key');
    return ByteData.sublistView(File(key).readAsBytesSync());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Files files;
  late QuestionBank bank;
  setUp(() async {
    files = _Files();
    bank = await QuestionBank.load(bundle: files);
  });
  List<Question> pack(String path) =>
      bank.questions.where((q) => q.packPath == path).toList();
  List<List<Question>> packs(int count) => [
    for (final path
        in bank.questions.map((q) => q.packPath).toSet().take(count))
      pack(path),
  ];

  test('startup reads only the index and text access fails loudly', () {
    expect(files.reads, ['assets/bank/index.json']);
    expect(bank.papers, isNotEmpty);
    expect(buildTimedExams(bank).any((m) => m.available), isTrue);
    final q = bank.questions.first;
    expect(q.preview, isNotEmpty);
    expect(q.key, isNotEmpty);
    for (final read in <Object? Function()>[
      () => q.body,
      () => q.options,
      () => q.prompt,
      () => q.explanation,
      () => q.solutionHtml,
      () => q.choiceNotes,
      () => q.review,
      () => q.presentation,
    ]) {
      expect(read, throwsStateError);
    }
  });

  test('simultaneous requests read a pack once', () async {
    final questions = pack('packs/national/korean.json');
    await Future.wait([
      bank.ensureLoaded(questions),
      bank.ensureLoaded([questions.last]),
    ]);
    await bank.ensureLoaded(questions);
    expect(files.packs, ['assets/bank/packs/national/korean.json']);
    expect(questions.every((q) => q.options.isNotEmpty), isTrue);
  });

  test('old packs are dropped, but never the ones on screen', () async {
    final groups = packs(12);
    final open = groups.first;
    bank.hold(open);
    await bank.ensureLoaded(open);
    for (final group in groups.skip(1)) {
      await bank.ensureLoaded(group);
    }
    bool loaded(List<Question> group) => group.every((q) => q.hasText);
    expect(loaded(open), isTrue);
    expect(groups.where(loaded).length, 8);
    expect(loaded(groups[1]), isFalse);
    expect(loaded(groups.last), isTrue);
    // A second screen on the same pack must not release the first one's text.
    bank.hold(open);
    bank.release(open);
    await bank.ensureLoaded(groups[1]);
    expect(loaded(open), isTrue);
    bank.release(open);
    await bank.ensureLoaded(groups[2]);
    expect(loaded(open), isFalse);
    // Dropped text can be read again.
    await bank.ensureLoaded(open);
    expect(open.first.presentation.stem, isNotEmpty);
  });

  test('one session may need more packs than are normally kept', () async {
    final groups = packs(12);
    final questions = [for (final group in groups) group.first];
    bank.hold(questions);
    await bank.ensureLoaded(questions);
    expect(questions.every((q) => q.hasText), isTrue);
    bank.release(questions);
    expect(questions.where((q) => q.hasText).length, 8);
  });

  test('a failed read changes no record and can be retried', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final paper = bank.papers.first;
    final mock = buildTimedExams(bank).firstWhere((m) => m.available);
    final before = storage.value;
    files.fail = true;
    for (final start in [
      () => c.openPaper(paper),
      () => c.start(paper.questions),
      () => c.startMock(mock),
    ]) {
      await expectLater(start(), throwsA(isA<QuestionTextException>()));
    }
    expect(storage.value, before);
    expect(c.session, isNull);
    expect(c.activeMock, isNull);
    expect(c.busy, isFalse);
    files.fail = false;
    await c.openPaper(paper);
    expect(c.sessionQuestions.every((q) => q.hasText), isTrue);
  });

  test('a repeated start is refused while text is being read', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    files.gate = Completer();
    final first = c.openPaper(bank.papers.first);
    expect(c.busy, isTrue);
    await expectLater(c.openPaper(bank.papers.last), throwsStateError);
    files.gate!.complete();
    await first;
    expect(c.session!['paperId'], bank.papers.first.id);
  });

  test(
    'saved work resumes and an expired mock is graded without text',
    () async {
      final storage = MemoryStorage();
      var c = await StudyController.load(storage, bank);
      final mock = buildTimedExams(bank).firstWhere((m) => m.available);
      await c.startMock(
        mock,
        now: DateTime.now().subtract(const Duration(days: 1)),
      );
      await c.openPaper(bank.papers.first);
      final other = _Files();
      final fresh = await QuestionBank.load(bundle: other);
      c = await StudyController.load(storage, fresh);
      expect(c.mockHistory.single['paperId'], mock.id);
      expect(c.canResume, isTrue);
      expect(other.packs, isEmpty);
    },
  );

  test(
    'text search covers the scope, keeps nothing and can be cancelled',
    () async {
      final scope = pack('packs/national/korean.json');
      await bank.ensureLoaded(scope);
      // A phrase from the middle of a passage, so the preview cannot match it.
      final target = scope.firstWhere(
        (q) => (q.data['text'] as String? ?? '').length > 300,
      );
      final phrase = (target.data['text'] as String? ?? target.prompt)
          .substring(200, 230)
          .toLowerCase();
      expect(target.matchesIndex(phrase), isFalse);
      final expected = {
        for (final q in scope)
          if ((q.data['text'] as String? ?? q.prompt).toLowerCase().contains(
            phrase,
          ))
            q.id,
      };
      final fresh = await QuestionBank.load(bundle: _Files());
      final cold = [for (final q in scope) fresh.byId[q.id]!];
      final found = await fresh.searchText(
        phrase,
        cold,
        cancelled: () => false,
      );
      expect(found, expected);
      expect(found, contains(target.id));
      expect(cold.any((q) => q.hasText), isFalse);
      expect(
        await fresh.searchText(phrase, cold, cancelled: () => true),
        isNull,
      );
    },
  );

  group('screens', () {
    void phone(WidgetTester tester) {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('home, library, shelf, review and mocks need no text', (
      tester,
    ) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      final q = bank.papers.first.first;
      await c.star(q.id);
      await c.savePaper(bank.papers.first, true);
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      for (var tab = 0; tab < 5; tab++) {
        await tester.tap(find.byType(NavigationDestination).at(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'tab $tab');
        if (tab == 3) {
          await tester.tap(find.text('즐겨찾기 1'));
          await tester.pumpAndSettle();
          expect(find.text(q.preview), findsOneWidget);
        }
      }
      await tester.pumpWidget(MaterialApp(home: MockLobby(controller: c)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(files.packs, isEmpty);
    });

    testWidgets('a resumed paper waits for its text and can retry', (
      tester,
    ) async {
      phone(tester);
      final storage = MemoryStorage();
      final first = await StudyController.load(storage, bank);
      await first.openPaper(bank.papers.first);

      final slow = _Files();
      final fresh = await QuestionBank.load(bundle: slow);
      final c = await StudyController.load(storage, fresh);
      slow
        ..gate = Completer()
        ..fail = true;
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      slow.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('문제 자료를 열지 못했습니다'), findsOneWidget);
      slow.fail = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.byType(PaperHtml), findsWidgets);
      expect(find.text('채점하기', skipOffstage: false), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('mock results load explanations for a restarted app', (
      tester,
    ) async {
      phone(tester);
      final storage = MemoryStorage();
      final first = await StudyController.load(storage, bank);
      await first.startMock(
        buildTimedExams(bank).firstWhere((m) => m.available),
      );
      await first.finishMock();
      final fresh = await QuestionBank.load(bundle: _Files());
      final c = await StudyController.load(storage, fresh);
      await tester.pumpWidget(
        MaterialApp(
          home: MockResultScreen(
            controller: c,
            result: Map<String, dynamic>.from(c.mockHistory.last),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.text('1번 · 미응답');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(PaperHtml), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('question finder searches my exam, then the chosen range', (
      tester,
    ) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      await tester.pumpWidget(MaterialApp(home: Home(controller: c)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pumpAndSettle();
      final finder = find.text('예제·즐겨찾기 문항으로 찾아보기');
      final scrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      for (var i = 0; i < 20 && finder.hitTestable().evaluate().isEmpty; i++) {
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      await tester.tap(finder);
      await tester.pumpAndSettle();

      Future<void> type(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Without my exam or a chosen range, no pack is read.
      await type('그림');
      await tester.pump(const Duration(seconds: 1));
      expect(files.packs, isEmpty);
      expect(find.textContaining('단원과 지문 앞부분에서'), findsOneWidget);

      await c.configureExam('psat7', ['psat7']);
      await type('그림에');
      await type('그림');
      expect(files.packs, isEmpty, reason: 'still typing');
      expect(find.text('지문 전체에서 찾는 중…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(files.packs, hasLength(3));
      expect(files.packs.every((p) => p.contains('/psat7/')), isTrue);
      expect(find.textContaining('내 시험('), findsOneWidget);

      files.fail = true;
      await type('자료');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('지문을 찾는 중 자료를 열지 못했습니다.'), findsOneWidget);
      files.fail = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('내 시험('), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
