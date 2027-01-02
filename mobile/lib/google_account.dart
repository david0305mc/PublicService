import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'sync_api.dart';

// Public OAuth identifiers, verified in Google Cloud project smart-gichul.
const googleWebClientId =
    '903313117552-9sfj21f6nk395e9tv0p1fvc4t1cq17td.apps.googleusercontent.com';
const googleAndroidClientId =
    '903313117552-6fg7t4r4vmutrggt0v7pc8gp2oug25l4.apps.googleusercontent.com';

class GoogleProfile {
  const GoogleProfile({
    required this.id,
    required this.email,
    this.displayName,
    this.idToken,
  });
  final String id;
  final String email;
  final String? displayName;

  /// Kept in memory only, to open the app session right after signing in.
  final String? idToken;
}

abstract class GoogleAccountGateway {
  bool get isApple => false;
  bool get supported;
  VoidCallback? onSignedOut;
  Future<GoogleProfile?> restore();
  Future<GoogleProfile> signIn();
  Future<void> signOut({bool revoke = false});
  void dispose() {}
}

class NativeGoogleAccountGateway extends GoogleAccountGateway {
  final GoogleSignIn _sdk = GoogleSignIn.instance;
  static Future<void>? _sdkInitialization;
  Future<void>? _initialization;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _events;
  bool _closed = false;

  // Only Android is configured. iOS needs its own Client ID and URL scheme.
  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _initialize() {
    if (!supported) throw StateError('Google platform configuration missing');
    return _initialization ??= () async {
      // Android identifies the installed package + signing certificate itself.
      // Do not pass the Android OAuth ID as clientId/serverClientId here.
      await (_sdkInitialization ??= _sdk.initialize(
        serverClientId: googleWebClientId,
      ));
      if (_closed) return;
      _events = _sdk.authenticationEvents.listen(
        (event) {
          if (event is GoogleSignInAuthenticationEventSignOut) {
            onSignedOut?.call();
          }
        },
        onError: (Object _) {
          onSignedOut?.call();
        },
      );
    }();
  }

  GoogleProfile _profile(GoogleSignInAccount user) {
    if (user.id.isEmpty ||
        user.email.isEmpty ||
        (user.authentication.idToken?.isEmpty ?? true)) {
      throw StateError('Google identity missing');
    }
    // SDK verifies Google sign-in. The token is never logged or persisted. It
    // is sent only to the app API, and only in builds with sync enabled.
    return GoogleProfile(
      id: user.id,
      email: user.email,
      displayName: user.displayName,
      idToken: user.authentication.idToken,
    );
  }

  @override
  Future<GoogleProfile?> restore() async {
    await _initialize();
    final user = await _sdk.attemptLightweightAuthentication();
    return user == null ? null : _profile(user);
  }

  @override
  Future<GoogleProfile> signIn() async {
    await _initialize();
    return _profile(await _sdk.authenticate());
  }

  @override
  Future<void> signOut({bool revoke = false}) async {
    if (_initialization == null) return;
    await _initialization;
    if (revoke) {
      await _sdk.disconnect();
    } else {
      await _sdk.signOut();
    }
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_events?.cancel());
  }
}

class GoogleAccountSession extends ChangeNotifier {
  GoogleAccountSession(this.gateway) {
    gateway.onSignedOut = () {
      profile = null;
      if (!_disposed) notifyListeners();
    };
  }
  final GoogleAccountGateway gateway;
  GoogleProfile? profile;
  String? message;
  bool busy = false;
  bool restoring = false;
  bool _disposed = false;
  int _epoch = 0;
  bool get supported => gateway.supported;
  bool get signedIn => profile != null;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  String _error(Object error) {
    if (error is SyncException) return syncProblemText(error.problem);

    if (gateway.isApple) {
      if (error is PlatformException && error.code == 'canceled') {
        return 'Apple 로그인을 취소했습니다.';
      }
      return 'Apple 로그인에 실패했습니다. Apple 계정과 인터넷 연결을 확인한 뒤 다시 시도해 주세요.';
    }
    if (error is GoogleSignInException) {
      return switch (error.code) {
        GoogleSignInExceptionCode.canceled =>
          'Google 로그인이 취소되었습니다. 계정 선택 후 취소로 끝나면 패키지명·서명 인증서 설정도 확인해 주세요.',
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          'Google 로그인 설정을 확인해 주세요. 설치된 앱의 패키지명과 SHA-1이 등록된 값과 일치해야 합니다.',
        GoogleSignInExceptionCode.interrupted =>
          'Google 로그인이 중단되었습니다. 다시 시도해 주세요.',
        _ => 'Google 로그인을 완료하지 못했습니다. 네트워크와 Google Play 서비스를 확인해 주세요.',
      };
    }
    return 'Google 로그인을 완료하지 못했습니다. 기존 학습 기록은 유지됩니다. 다시 시도하거나 게스트로 시작해 주세요.';
  }

  Future<void> restore() async {
    if (!supported || busy || restoring || signedIn) return;
    final epoch = ++_epoch;
    restoring = true;
    _notify();
    try {
      final restored = await gateway.restore().timeout(
        const Duration(seconds: 12),
      );
      if (!_disposed && epoch == _epoch) profile = restored;
    } catch (_) {
      if (!_disposed && epoch == _epoch) {
        profile = null;
        message = 'Google 계정을 다시 확인해 주세요. 게스트로도 학습할 수 있습니다.';
      }
    } finally {
      if (epoch == _epoch) {
        restoring = false;
        _notify();
      }
    }
  }

  /// [again] asks Google for a new login even though one is known, which a
  /// server session that has ended needs.
  Future<bool> signIn({
    required Future<void> Function(GoogleProfile profile) saveEntry,
    bool again = false,
  }) async {
    if (busy || restoring) return false;
    if (signedIn && !again) return true;
    if (!supported) {
      message = '이 플랫폼의 Google 로그인은 아직 설정되지 않았습니다. Android에서 먼저 연결합니다.';
      _notify();
      return false;
    }
    final epoch = ++_epoch;
    var kept = profile;
    busy = true;
    message = null;
    _notify();
    try {
      final next = await gateway.signIn();
      if (next.id.isEmpty || (!gateway.isApple && next.email.isEmpty)) {
        throw StateError('Invalid identity');
      }
      if (_disposed || epoch != _epoch) return false;
      try {
        await saveEntry(next);
      } catch (_) {
        kept = null;
        await gateway.signOut();
        rethrow;
      }
      if (_disposed || epoch != _epoch) return false;
      profile = gateway.isApple ? GoogleProfile(id: next.id, email: '') : next;
      return true;
    } catch (error) {
      if (epoch == _epoch) {
        profile = kept;
        message = _error(error);
      }
      return false;
    } finally {
      if (epoch == _epoch) {
        busy = false;
        _notify();
      }
    }
  }

  Future<bool> signOut({bool revoke = false}) async {
    if (busy) return false;
    ++_epoch;
    restoring = false;
    busy = true;
    message = null;
    profile = null;
    _notify();
    try {
      await gateway.signOut(revoke: revoke);
      return true;
    } catch (_) {
      message = '기기의 계정 표시는 지웠지만 Google 연결 종료를 확인하지 못했습니다. 다시 시도해 주세요.';
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_epoch;
    gateway.onSignedOut = null;
    gateway.dispose();
    super.dispose();
  }
}

class GoogleAccountScope extends InheritedNotifier<GoogleAccountSession> {
  const GoogleAccountScope({
    super.key,
    required GoogleAccountSession session,
    required super.child,
  }) : super(notifier: session);
  static GoogleAccountSession? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<GoogleAccountScope>()
      ?.notifier;
}
