// Installed in the isolated Note test directory by note-bundle.yml.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/app_update.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  testWidgets('Note opens offline with no unconfigured login', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final storage = MemoryStorage()..guestEntryAccepted = false;
    final bank = await QuestionBank.loadAll();
    final c = await StudyController.load(storage, bank);
    await c.skipExamIntro();
    await tester.pumpWidget(GongbuApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('기출노트'), findsOneWidget);
    expect(find.text('Google로 계속하기'), findsNothing);
    final guest = find.text('게스트로 시작하기');
    await tester.ensureVisible(guest);
    await tester.tap(guest);
    await tester.pumpAndSettle();
    expect(c.guestEntryAccepted, isTrue);
    expect(appPlayStoreUrl.queryParameters['id'], 'kr.smartgichul.note');
  });
}
