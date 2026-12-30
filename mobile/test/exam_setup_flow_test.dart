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
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> select(WidgetTester tester, String label) async {
    final choice = find.widgetWithText(ChoiceChip, label);
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
  }

  Future<void> job(WidgetTester tester, String name) async {
    final dropdown = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    // Switching grades can open a long menu near the matching job.
    final menu = find.byType(ListView).last;
    final scroll = find.descendant(of: menu, matching: find.byType(Scrollable));
    tester.state<ScrollableState>(scroll.first).position.jumpTo(0);
    await tester.pumpAndSettle();
    final item = find.descendant(of: menu, matching: find.text(name));
    await tester.scrollUntilVisible(item, 160, scrollable: scroll.first);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  String? chosenJob(WidgetTester tester) => tester
      .state<FormFieldState<String>>(
        find.byType(DropdownButtonFormField<String>),
      )
      .value;

  testWidgets(
    'civil grades remember jobs and sources and save without losing study data',
    (tester) async {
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
      await tester.tap(find.text('9급 일반토목').first);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, '공무원'), findsOneWidget);
      expect(find.text('급수'), findsOneWidget);
      expect(find.text('직렬'), findsOneWidget);
      expect(chosenJob(tester), 'civil-9');

      await select(tester, '7급');
      expect(find.text('7급은 현재 국가직 자료를 제공합니다.'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, '지방직'), findsNothing);
      await job(tester, '재경');
      expect(chosenJob(tester), 'finance-7');
      await select(tester, '9급');
      expect(chosenJob(tester), 'civil-9');
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, '지방직'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, '국가직'))
            .selected,
        isFalse,
      );
      await select(tester, '7급');
      expect(chosenJob(tester), 'finance-7');
      await select(tester, '공인중개사');
      expect(find.text('급수'), findsNothing);
      await select(tester, '공무원');
      expect(chosenJob(tester), 'finance-7');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(c.export(), before);

      await tester.tap(find.text('9급 일반토목').first);
      await tester.pumpAndSettle();
      await select(tester, '7급');
      await job(tester, '재경');
      await tester.ensureVisible(find.text('내 시험 저장'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('내 시험 저장'));
      await tester.pumpAndSettle();
      final restored = await StudyController.load(storage, bank);
      expect(restored.examTrack!['id'], 'finance-7');
      expect(restored.state['settings']['mobileExamSources'], ['national7']);
      expect(restored.bookmarks, contains(question.id));
      expect(restored.session!['ids'], [question.id]);
      expect(tester.takeException(), isNull);
    },
  );

  for (final entry in {
    'civil-9': ['local'],
    'librarian-9': ['local'],
    'admin-7': ['national7'],
    'finance-7': ['national7'],
  }.entries) {
    testWidgets('legacy ${entry.key} opens its saved civil grade and job', (
      tester,
    ) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      await c.configureExam(entry.key, entry.value);
      final before = c.export();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text(c.examTitle).first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '공무원'))
            .selected,
        isTrue,
      );
      final grade = entry.key.endsWith('-7') ? '7급' : '9급';
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, grade))
            .selected,
        isTrue,
      );
      expect(chosenJob(tester), entry.key);
      expect(c.export(), before);
      expect(tester.takeException(), isNull);
    });
  }
}
