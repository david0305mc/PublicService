import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart'
    as platform;
import 'package:gongbu_mobile/google_account.dart';
import 'package:gongbu_mobile/main.dart';
import 'package:gongbu_mobile/login_screen.dart';
import 'package:gongbu_mobile/study.dart';

import 'google_fake.dart';
import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });

  testWidgets(
    'Google SDK success opens home, preserves guest data and labels local-only storage',
    (tester) async {
      final storage = MemoryStorage()..guestEntryAccepted = false;
      final c = await StudyController.load(storage, bank);
      await c.skipExamIntro();
      await c.star(bank.questions.first.id);
      await c.start([bank.questions.first]);
      final before = c.export();
      final guest = c.guestId;
      final gateway = FakeGoogleGateway();
      await tester.pumpWidget(GongbuApp(controller: c, googleGateway: gateway));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Google로 계속하기'));
      await tester.tap(find.text('Google로 계속하기'));
      await tester.pumpAndSettle();
      expect(gateway.signIns, 1);
      expect(find.byType(Home), findsOneWidget);
      expect(find.text('Google · 기기 저장'), findsOneWidget);
      expect(c.export(), before);
      expect(c.guestId, guest);
      expect(c.guestEntryAccepted, false);
      expect(storage.value, isNot(contains('learner@example.com')));
      await tester.tap(find.text('마이페이지'));
      await tester.pumpAndSettle();
      expect(find.text('Google 계정 연결됨'), findsOneWidget);
      expect(find.text('learner@example.com'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Google 연결 해제'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(IndexedStack),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Google 연결 해제')),
        alignment: 0.35,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Google 연결 해제'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('계속'));
      await tester.pumpAndSettle();
      expect(gateway.revoked, true);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(c.export(), before);
      expect(c.canResume, true);
    },
  );

  testWidgets(
    'Google cancellation and configuration errors stay signed out without leaking provider details',
    (tester) async {
      final c = await StudyController.load(
        MemoryStorage()..guestEntryAccepted = false,
        bank,
      );
      await c.skipExamIntro();
      final gateway = FakeGoogleGateway()
        ..failure = const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'private-provider-token',
        );
      await tester.pumpWidget(GongbuApp(controller: c, googleGateway: gateway));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Google로 계속하기'));
      await tester.tap(find.text('Google로 계속하기'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.textContaining('로그인이 취소'), findsOneWidget);
      expect(find.textContaining('private-provider-token'), findsNothing);
      expect(c.guestEntryAccepted, false);
      gateway.failure = const GoogleSignInException(
        code: GoogleSignInExceptionCode.clientConfigurationError,
        description: 'private-config',
      );
      await tester.ensureVisible(find.text('Google로 계속하기'));
      await tester.tap(find.text('Google로 계속하기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('패키지명과 SHA-1'), findsOneWidget);
      expect(find.textContaining('private-config'), findsNothing);
    },
  );

  test(
    'preference failure rolls Google back before publishing the profile',
    () async {
      final gateway = FakeGoogleGateway();
      final session = GoogleAccountSession(gateway);
      final result = await session.signIn(
        saveEntry: (_) async {
          throw StateError('disk full');
        },
      );
      expect(result, false);
      expect(session.signedIn, false);
      expect(gateway.signOuts, 1);
      session.dispose();
    },
  );

  test('late restore cannot replace an explicit guest choice', () async {
    final gateway = FakeGoogleGateway()
      ..pendingRestore = Completer<GoogleProfile?>();
    final session = GoogleAccountSession(gateway);
    final restoring = session.restore();
    await Future<void>.delayed(Duration.zero);
    await session.signOut();
    gateway.pendingRestore!.complete(gateway.next);
    await restoring;
    expect(session.signedIn, false);
    expect(session.restoring, false);
    session.dispose();
  });

  testWidgets(
    'cached SDK account can restore without changing local learning data',
    (tester) async {
      final c = await StudyController.load(
        MemoryStorage()
          ..guestEntryAccepted = false
          ..googleEntryPreferred = true,
        bank,
      );
      await c.skipExamIntro();
      final gateway = FakeGoogleGateway();
      gateway.previous = gateway.next;
      final before = c.export();
      await tester.pumpWidget(GongbuApp(controller: c, googleGateway: gateway));
      await tester.pumpAndSettle();
      expect(find.text('Google · 기기 저장'), findsOneWidget);
      expect(gateway.signIns, 0);
      expect(c.export(), before);
    },
  );

  test('native Android adapter passes Web ID, authenticates and revokes via the official SDK', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final native = FakeGooglePlatform();
    platform.GoogleSignInPlatform.instance = native;
    final gateway = NativeGoogleAccountGateway();
    final profile = await gateway.signIn();
    expect(native.parameters!.serverClientId, googleWebClientId);
    expect(native.parameters!.clientId, null);
    expect(native.parameters!.serverClientId, isNot(googleAndroidClientId));
    expect(profile.id, 'native-subject');
    expect(native.authentications, 1);
    expect(
      jsonEncode({'email': profile.email}),
      isNot(contains('synthetic-native-token')),
    );
    await gateway.signOut(revoke: true);
    expect(native.revocations, 1);
    await gateway.signOut();
    expect(native.signOuts, 1);
    gateway.dispose();
  });
}

class FakeGooglePlatform extends platform.GoogleSignInPlatform {
  platform.InitParameters? parameters;
  int authentications = 0, revocations = 0, signOuts = 0;
  @override
  Future<void> init(platform.InitParameters params) async {
    parameters = params;
  }

  @override
  Future<platform.AuthenticationResults?> attemptLightweightAuthentication(
    platform.AttemptLightweightAuthenticationParameters params,
  ) async => null;
  @override
  bool supportsAuthenticate() => true;
  @override
  Future<platform.AuthenticationResults> authenticate(
    platform.AuthenticateParameters params,
  ) async {
    authentications++;
    return const platform.AuthenticationResults(
      user: platform.GoogleSignInUserData(
        id: 'native-subject',
        email: 'native@example.com',
        displayName: 'Native Test',
        photoUrl: null,
      ),
      authenticationTokens: platform.AuthenticationTokenData(
        idToken: 'synthetic-native-token',
      ),
    );
  }

  @override
  bool authorizationRequiresUserInteraction() => true;
  @override
  Future<platform.ClientAuthorizationTokenData?>
  clientAuthorizationTokensForScopes(
    platform.ClientAuthorizationTokensForScopesParameters params,
  ) async => throw StateError('Extra scopes must not be requested');
  @override
  Future<platform.ServerAuthorizationTokenData?>
  serverAuthorizationTokensForScopes(
    platform.ServerAuthorizationTokensForScopesParameters params,
  ) async => throw StateError('No code exchange in this app-only change');
  @override
  Future<void> signOut(platform.SignOutParams params) async {
    signOuts++;
  }

  @override
  Future<void> disconnect(platform.DisconnectParams params) async {
    revocations++;
  }
}
