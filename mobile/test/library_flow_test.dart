import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
    if (const bool.fromEnvironment('CAPTURE_LIBRARY')) {
      for (final entry in {
        'Roboto': '/System/Library/Fonts/AppleSDGothicNeo.ttc',
        'MaterialIcons': '../.deployment/flutter-sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      }.entries) {
        final file = File(entry.value);
        if (await file.exists()) {
          final font = FontLoader(entry.key)
            ..addFont(
              file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
            );
          await font.load();
        }
      }
    }
  });
  void phone(WidgetTester tester, {double scale = 1}) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_LIBRARY')) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final directory = Directory('../.deployment/mobile-preview');
      await directory.create(recursive: true);
      await File('${directory.path}/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('small screen with large text can start from the daily goal', (
    tester,
  ) async {
    phone(tester, scale: 1.5);
    tester.view.physicalSize = const Size(320, 680);
    final c = await StudyController.load(MemoryStorage(), bank);
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('문제 고르기'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('8급 간호 selects only local papers and restores the track', (
    tester,
  ) async {
    phone(tester);
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 시험 설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '8급'));
    await tester.pumpAndSettle();
    expect(find.text('간호'), findsOneWidget);
    await tester.ensureVisible(find.text('내 시험 저장'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 시험 저장'));
    await tester.pumpAndSettle();
    final restored = await StudyController.load(storage, bank);
    expect(restored.examTitle, '8급 간호');
    expect(restored.myPapers.every((p) => p.source == 'local'), isTrue);
    final nursing = restored.myPapers.singleWhere(
      (p) => p.subject == 'nursing',
    );
    expect(nursing.questions, hasLength(20));
    expect(nursing.coverTitle, '지방직\n8급');
  });

  testWidgets(
    'exam type groups realtor stages and preserves draft and saved settings',
    (tester) async {
      phone(tester, scale: 1.5);
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('civil-9', ['local']);
      await c.star(bank.questions.first.id);
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('9급 일반토목').first);
      await tester.pumpAndSettle();
      expect(find.text('시험 구분'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '공무원'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '7급'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '9급'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '공무원 9급'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, '공무원 국가직 7급'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, '공인중개사 1차'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, '공인중개사 2차'), findsNothing);
      expect(find.text('시험 차수'), findsNothing);
      for (final label in ['공인중개사', '한국사능력검정시험', '공무원']) {
        final choice = find.widgetWithText(ChoiceChip, label);
        await tester.ensureVisible(choice);
        await tester.pumpAndSettle();
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(tester.widget<ChoiceChip>(choice).selected, isTrue);
        expect(tester.takeException(), isNull);
      }
      final realtor = find.widgetWithText(ChoiceChip, '공인중개사');
      await tester.ensureVisible(realtor);
      await tester.pumpAndSettle();
      await tester.tap(realtor);
      await tester.pumpAndSettle();
      expect(find.text('시험 차수'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      final stage2 = find.widgetWithText(ChoiceChip, '2차');
      await tester.ensureVisible(stage2);
      await tester.pumpAndSettle();
      await tester.tap(stage2);
      await tester.pumpAndSettle();
      // Switching the parent exam preserves its selected stage in this draft.
      await tester.tap(find.widgetWithText(ChoiceChip, '공무원'));
      await tester.pumpAndSettle();
      await tester.tap(realtor);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(stage2).selected, isTrue);
      // Closing without saving preserves the stored civil exam and sources.
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(c.examTrack!['id'], 'civil-9');
      expect(c.state['settings']['mobileExamSources'], ['local']);
      await tester.tap(find.text('9급 일반토목').first);
      await tester.pumpAndSettle();
      await tester.tap(realtor);
      await tester.pumpAndSettle();
      await tester.ensureVisible(stage2);
      await tester.pumpAndSettle();
      await tester.tap(stage2);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('내 시험 저장'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('내 시험 저장'));
      await tester.pumpAndSettle();
      final restored = await StudyController.load(storage, bank);
      expect(restored.examTrack!['id'], 'realtor-stage2');
      expect(restored.state['settings']['mobileExamSources'], [
        'realtor-stage2',
      ]);
      expect(restored.bookmarks, contains(bank.questions.first.id));
      expect(tester.takeException(), isNull);
    },
  );

  for (final stage in ['1', '2']) {
    testWidgets('saved realtor stage $stage reopens under one exam type', (
      tester,
    ) async {
      phone(tester, scale: 1.5);
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.configureExam('realtor-stage$stage', ['realtor-stage$stage']);
      final saved = c.export();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('$stage차 공인중개사').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '공인중개사'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '$stage차'))
            .selected,
        isTrue,
      );
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(c.export(), saved);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'choose civil exam, save a real paper, study, and resume from home',
    (tester) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: GongbuApp(controller: c),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, boundary, 'start');
      expect(find.text('문제 고르기'), findsOneWidget);
      await tester.tap(find.text('내 시험 설정'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      // Additional tracks can put this entry outside the lazily built menu.
      final civil = find.text('일반토목');
      await tester.scrollUntilVisible(
        civil,
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(civil);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('내 시험 저장'));
      await tester.tap(find.text('내 시험 저장'));
      await tester.pumpAndSettle();
      expect(c.examTitle, '9급 일반토목');
      await tester.tap(find.byType(NavigationDestination).at(1));
      await tester.pumpAndSettle();
      final paper = bank.papers.firstWhere(
        (p) =>
            p.subject == 'mechanics' &&
            p.source == 'national' &&
            p.year == 2026,
      );
      final title = find.byWidgetPredicate(
        (w) => w is Text && w.data == paper.title,
      );
      await tester.enterText(find.byType(TextField), paper.title);
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      await tester.tap(title);
      await tester.pumpAndSettle();
      await tester.tap(find.text('내 책장에 담기'));
      await tester.pumpAndSettle();
      expect(c.paperSaved(paper), isTrue);
      await capture(tester, boundary, 'library');
      await tester.tap(find.byType(NavigationDestination).at(2));
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      await capture(tester, boundary, 'bookshelf');
      await tester.tap(title);
      await tester.pumpAndSettle();
      await tester.tap(find.text('학습 시작'));
      await tester.pumpAndSettle();
      expect(c.session!['paperId'], paper.id);
      await c.answer(
        paper.first,
        paper.first.key.first,
        'sure',
        now: DateTime(2026, 12, 20),
        elapsedMs: 45000,
      );
      await c.next();
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(0));
      await tester.pumpAndSettle();
      expect(find.text('이어 풀기'), findsOneWidget);
      if (const bool.fromEnvironment('CAPTURE_LIBRARY')) {
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
      await capture(tester, boundary, 'home');
      await tester.ensureVisible(find.text('이어 풀기'));
      await tester.tap(find.text('이어 풀기'));
      await tester.pumpAndSettle();
      await capture(tester, boundary, 'reader');
      expect(c.session!['index'], 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'today review starts exactly the due batch and leaves paper checkpoints intact',
    (tester) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      final paper = bank.papers.firstWhere((p) => p.subject == 'mechanics');
      await c.openPaper(paper);
      await c.answer(
        paper.first,
        paper.first.key.first,
        'unsure',
        now: DateTime(2020, 1, 1),
      );
      await c.next();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NavigationDestination).at(3));
      await tester.pumpAndSettle();
      expect(find.text('이번에 1문제'), findsOneWidget);
      await tester.ensureVisible(find.text('복습 시작하기'));
      await tester.tap(find.text('복습 시작하기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('새로 시작'));
      await tester.pumpAndSettle();
      expect(c.session!['ids'], [paper.first.id]);
      expect(c.session!['mode'], 'review');
      expect(c.paperCheckpoint(paper)!['index'], 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('all five tabs remain usable with larger phone text', (
    tester,
  ) async {
    phone(tester, scale: 1.6);
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('civil-9', ['national', 'local']);
    await c.savePaper(
      bank.papers.firstWhere((p) => p.subject == 'mechanics'),
      true,
    );
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    for (var tab = 0; tab < 5; tab++) {
      await tester.tap(find.byType(NavigationDestination).at(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  });

  testWidgets(
    'error-report copy contains question identity and sources without claiming delivery',
    (tester) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      final q = bank.questions.firstWhere((q) => q.subject == 'mechanics');
      await c.start([q]);
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = call.arguments['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(MaterialApp(home: Reader(controller: c)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('문항 오류 제보'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '도면의 표시를 확인해 주세요.');
      await tester.tap(find.text('내용 복사'));
      await tester.pumpAndSettle();
      expect(clipboard, contains(q.id));
      expect(clipboard, contains(q.data['sourceUrl']));
      expect(clipboard, contains('도면의 표시를 확인해 주세요.'));
      expect(find.textContaining('제보 내용을 복사했어요'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
