import 'dart:async';

import 'package:gongbu_mobile/google_account.dart';

class FakeGoogleGateway extends GoogleAccountGateway {
  FakeGoogleGateway({this.available = true});
  final bool available;
  @override
  bool get supported => available;
  GoogleProfile next = const GoogleProfile(
    id: 'test-google-subject',
    email: 'learner@example.com',
    displayName: '테스트 수험생',
  );
  GoogleProfile? previous;
  Completer<GoogleProfile?>? pendingRestore;
  Object? failure;
  int signIns = 0;
  int restores = 0;
  int signOuts = 0;
  bool revoked = false;
  @override
  Future<GoogleProfile?> restore() async {
    restores++;
    return pendingRestore == null ? previous : pendingRestore!.future;
  }

  @override
  Future<GoogleProfile> signIn() async {
    signIns++;
    if (failure != null) throw failure!;
    return next;
  }

  @override
  Future<void> signOut({bool revoke = false}) async {
    signOuts++;
    revoked = revoke;
    onSignedOut?.call();
  }
}
