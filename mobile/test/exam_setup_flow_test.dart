import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/login_screen.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());

  void phone(WidgetTester tester, {double scale = 1.5, double height = 800}) {
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  // The back tooltip is Korean, so tester.pageBack cannot find it.
  Future<void> back(WidgetTester tester) =>
      tap(tester, find.byType(BackButton));

  Future<void> chip(WidgetTester tester, String label) =>
      tap(tester, find.widgetWithText(ChoiceChip, label));

  Future<void> job(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField), name);
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(ListTile, name).first);
  }

  Finder start() => find.widgetWithText(FilledButton, '이 시험으로 시작');
  bool canStart(WidgetTester tester) =>
      tester.widget<FilledButton>(start()).onPressed != null;
  bool sourceOn(WidgetTester tester, String label) => tester
      .widget<FilterChip>(find.widgetWithText(FilterChip, label))
      .selected;

  Future<void> changeFrom(WidgetTester tester, String title) async {
    await tap(tester, find.text(title).first);
    expect(find.text('시험 변경'), findsWidgets);
  }

  testWidgets('first launch goes from guest entry to the picker to home once', (
    tester,
  ) async {
    phone(tester);
    final storage = MemoryStorage()..guestEntryAccepted = false;
    final c = await StudyController.load(storage, bank);
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tap(tester, find.text('게스트로 시작하기'));
    expect(find.text('어떤 시험을 준비하세요?'), findsOneWidget);
    expect(find.text('공무원'), findsOneWidget);
    expect(find.text('자격증'), findsOneWidget);
    expect(find.text('운전면허'), findsNothing);
    expect(find.text('최근 시험'), findsNothing);
    await tap(tester, find.text('자격증'));
    expect(canStart(tester), isFalse);
    await tap(tester, find.widgetWithText(ListTile, '공인중개사 1차'));
    expect(find.textContaining('20권 · 800문항'), findsWidgets);
    await tap(tester, start());
    expect(find.byType(Home), findsOneWidget);
    expect(find.text('공인중개사 1차'), findsOneWidget);

    final reopened = await StudyController.load(storage, bank);
    expect(reopened.examTrack!['id'], 'realtor-stage1');
    await tester.pumpWidget(
      GongbuApp(key: const ValueKey('reopened'), controller: reopened),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Home), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('choosing later opens everything and is not asked again', (
    tester,
  ) async {
    phone(tester);
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.star(bank.questions.first.id);
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    // Looking into a category and going back must not count as a choice.
    await tap(tester, find.text('공무원'));
    await back(tester);
    expect(c.needsExamIntro, isTrue);
    storage.fail = true;
    await tap(tester, find.text('나중에 고르기'));
    expect(find.byType(Home), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
    storage.fail = false;
    await tap(tester, find.text('나중에 고르기'));
    expect(find.byType(Home), findsOneWidget);
    expect(find.text('내 시험 설정'), findsOneWidget);
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.needsExamIntro, isFalse);
    expect(reopened.examConfigured, isFalse);
    expect(reopened.bookmarks, contains(bank.questions.first.id));
    expect(tester.takeException(), isNull);
  });

  testWidgets('levels remember jobs and sources; leaving saves nothing', (
    tester,
  ) async {
    phone(tester);
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('civil-9', ['local']);
    final question = bank.questions.first;
    await c.star(question.id);
    await c.start([question]);
    final before = c.export();
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    await changeFrom(tester, '9급 일반토목');
    await tap(tester, find.text('공무원'));
    expect(sourceOn(tester, '지방직'), isTrue);
    expect(sourceOn(tester, '국가직'), isFalse);
    expect(find.textContaining('9급 일반토목 · 수록'), findsOneWidget);

    await chip(tester, '7급');
    expect(canStart(tester), isFalse);
    expect(find.widgetWithText(FilterChip, '지방직'), findsNothing);
    await job(tester, '재경');
    expect(find.textContaining('국가직 7급 재경 · 수록'), findsOneWidget);
    await chip(tester, '지방직');
    expect(canStart(tester), isFalse);
    await tester.enterText(find.byType(TextField), '재경');
    await tester.pumpAndSettle();
    expect(find.text('찾는 직렬이 없어요. 다른 급수도 확인해 보세요.'), findsOneWidget);
    await job(tester, '전기');
    expect(find.textContaining('일부 과목 수록'), findsOneWidget);
    await chip(tester, '9급');
    expect(find.textContaining('9급 일반토목 · 수록'), findsOneWidget);
    expect(sourceOn(tester, '국가직'), isFalse);
    await tap(tester, find.widgetWithText(FilterChip, '지방직'));
    expect(find.text('시행처를 하나 이상 골라 주세요.'), findsOneWidget);
    expect(canStart(tester), isFalse);
    await chip(tester, '7급');
    expect(find.textContaining('지방직 7급 전기 · 수록'), findsOneWidget);
    await back(tester);
    await back(tester);
    expect(find.byType(Home), findsOneWidget);
    expect(c.export(), before);

    await changeFrom(tester, '9급 일반토목');
    await tap(tester, find.text('공무원'));
    await chip(tester, '7급');
    await job(tester, '재경');
    await tap(tester, start());
    expect(find.byType(Home), findsOneWidget);
    final restored = await StudyController.load(storage, bank);
    expect(restored.examTrack!['id'], 'finance-7');
    expect(restored.state['settings']['mobileExamSources'], ['national7']);
    expect(restored.bookmarks, contains(question.id));
    expect(restored.session!['ids'], [question.id]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a recent exam is switched back in one tap with its sources', (
    tester,
  ) async {
    phone(tester);
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.configureExam('civil-9', ['local']);
    await c.configureExam('hann-advanced', ['hann']);
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    await changeFrom(tester, '한능검 심화');
    expect(find.text('최근 시험'), findsOneWidget);
    expect(find.text('지금 선택한 시험'), findsOneWidget);
    final before = c.export();
    await tap(tester, find.widgetWithText(ListTile, '한능검 심화'));
    expect(find.byType(Home), findsOneWidget);
    expect(c.export(), before);
    await changeFrom(tester, '한능검 심화');
    await tap(tester, find.widgetWithText(ListTile, '9급 일반토목'));
    expect(find.text('시험 변경'), findsOneWidget); // The home tile's hint.
    expect(c.examTrack!['id'], 'civil-9');
    expect(c.state['settings']['mobileExamSources'], ['local']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every exam can be found and reopens where it was chosen', (
    tester,
  ) async {
    phone(tester, scale: 1, height: 9000);
    final c = await StudyController.load(MemoryStorage(), bank);
    final seen = <String>[];
    await c.skipExamIntro();
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    await tap(tester, find.text('내 시험 설정'));
    int rows() => tester.widgetList(find.byType(ListTile)).length;
    await tap(tester, find.text('자격증'));
    seen.add('자격증 ${rows()}');
    await back(tester);
    await tap(tester, find.text('공무원'));
    var civil = 0;
    for (final level in ['9급', '8급', '7급', '5급']) {
      await chip(tester, level);
      final offices = level == '7급' ? ['국가직', '지방직'] : [''];
      for (final office in offices) {
        if (office.isNotEmpty) await chip(tester, office);
        civil += rows();
      }
    }
    seen.add('공무원 $civil');
    expect(seen, ['자격증 7', '공무원 ${bank.tracks.length - 7}']);
  });

  for (final entry in {
    'civil-9': '공무원',
    'nursing-8': '공무원',
    'finance-7': '공무원',
    'local7': '공무원',
    'psat5': '공무원',
    'regional9': '공무원',
    'realtor-stage2': '자격증',
    'hann-advanced': '자격증',
    'industrial-safety-written': '자격증',
    'electrical-engineer-written': '자격증',
    'electrical-craftsman-written': '자격증',
  }.entries) {
    testWidgets('saved ${entry.key} reopens selected without changes', (
      tester,
    ) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      final track = bank.tracks.firstWhere((t) => t['id'] == entry.key);
      await c.configureExam(entry.key, examSourcesOf(track));
      final before = c.export();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await changeFrom(tester, c.examTitle);
      await tap(tester, find.text(entry.value));
      expect(find.textContaining('${c.examTitle} · 수록'), findsOneWidget);
      expect(canStart(tester), isTrue);
      expect(c.export(), before);
      expect(tester.takeException(), isNull);
    });
  }
}
