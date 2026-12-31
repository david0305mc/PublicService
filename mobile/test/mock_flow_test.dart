import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'incomplete_bank.dart';
import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets(
    'home opens complete historical exams and keeps incomplete session2 locked',
    (tester) async {
      phone(tester);
      final short = withhold(bank, 'realtor-37-stage2-session2-24');
      final c = await StudyController.load(MemoryStorage(), short);
      await c.skipExamIntro();
      await tester.pumpWidget(GongbuApp(controller: c));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('실전 모의고사'));
      await tester.tap(find.text('실전 모의고사'));
      await tester.pumpAndSettle();
      expect(find.text('실전 모의고사'), findsOneWidget);
      expect(
        buildTimedExams(bank)
            .where((p) => p.profile == 'realtor-stage2' && !p.available),
        isEmpty,
      );
      final exams = buildTimedExams(short);
      expect(
        exams.where(
          (p) =>
              p.profile == 'realtor-stage2' &&
              p.questions.first.year == 2026 &&
              !p.available,
        ),
        hasLength(1),
      );
      expect(
        exams
            .where(
              (p) =>
                  p.questions.first.year == 2017 &&
                  p.profile == 'realtor-stage1',
            )
            .single
            .available,
        true,
      );
      expect(
        exams
            .singleWhere(
              (p) =>
                  p.questions.first.year == 2018 &&
                  p.profile == 'realtor-stage1',
            )
            .available,
        true,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'last mock result and expanded explanation clear Android navigation',
    (tester) async {
      phone(tester);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.padding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.resetPadding);
      final c = await StudyController.load(MemoryStorage(), bank);
      final paper = buildTimedExams(bank)
          .firstWhere((p) => p.profile == 'realtor-stage1' && p.available);
      await c.startMock(paper);
      await c.finishMock();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          supportedLocales: const [Locale('ko')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: MockResultScreen(
            controller: c,
            result: Map<String, dynamic>.from(c.mockHistory.last),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final last = find.text('${paper.questions.length}번 · 미응답');
      await tester.scrollUntilVisible(
        last,
        450,
        scrollable: find.byType(Scrollable).first,
      );
      Future<void> checkBottom() async {
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(
          tester
              .getBottomRight(
                find.ancestor(of: last, matching: find.byType(ExpansionTile)),
              )
              .dy,
          lessThanOrEqualTo(640 - 48 - 20),
        );
      }

      await checkBottom();
      await tester.tap(last);
      await tester.pumpAndSettle();
      await checkBottom();
      final evidence = find.text('해설 근거 원문');
      await tester.ensureVisible(evidence);
      await tester.pumpAndSettle();
      await tester.tap(evidence);
      await tester.pumpAndSettle();
      await checkBottom();
      expect(find.text('공식 최종정답').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'draft selection never reveals answers, pause hides questions, timeout shows result',
    (tester) async {
      phone(tester);
      final c = await StudyController.load(MemoryStorage(), bank);
      final paper = buildTimedExams(bank)
          .firstWhere((p) => p.profile == 'realtor-stage1' && p.available);
      await c.startMock(paper);
      await tester.pumpWidget(
        MaterialApp(home: TimedExamScreen(controller: c)),
      );
      await tester.pumpAndSettle();
      expect(find.text('채점하기'), findsNothing);
      expect(find.text('공식 최종정답:'), findsNothing);
      final option = find.byKey(const ValueKey('mock-option-0'));
      await tester.scrollUntilVisible(
        option,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(c.activeMock!['answers'][paper.questions.first.id], 0);
      expect(c.attempts, isEmpty);
      await tester.tap(find.byIcon(Icons.pause));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mock-option-0')), findsNothing);
      expect(find.textContaining('일시정지 ·'), findsOneWidget);
      await tester.tap(find.text('모의고사 재개'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        option,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('mock-option-0')), findsOneWidget);
      c.activeMock!['remainingMs'] = 0;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('모의고사 결과'), findsOneWidget);
      expect(find.text('시간 종료로 자동 제출했습니다.'), findsOneWidget);
      expect(c.mockHistory, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
