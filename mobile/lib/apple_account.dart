import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'google_account.dart';
import 'sync_api.dart';

const _channel = MethodChannel('app.david.smartstudy/apple');

class NativeAppleGateway extends GoogleAccountGateway {
  @override
  bool get isApple => true;

  void observeChanges(Future<void> Function() check) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'credentialChanged') await check();
    });
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
  }

  @override
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  // SyncService restores the API session from Keychain. Never present an
  // interactive Apple dialog during launch or pretend to recover an ID token.
  @override
  Future<GoogleProfile?> restore() async => null;
  @override
  Future<void> signOut({bool revoke = false}) async {}

  @override
  Future<GoogleProfile> signIn() async {
    final rng = Random.secure();
    final nonce = sha256
        .convert(List.generate(32, (_) => rng.nextInt(256)))
        .toString();
    final result = await _channel.invokeMapMethod<String, String>(
      'signIn',
      nonce,
    );
    final token = result?['token'];
    final user = result?['user'];
    if (token == null ||
        user == null ||
        user.isEmpty ||
        token.split('.').length != 3) {
      throw const FormatException('Incomplete Apple response');
    }
    // Correlate the response with this prompt. Signature verification remains
    // mandatory on the server, which alone issues the persistent app session.
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[1]))),
    );
    if (payload is! Map ||
        payload['nonce'] != nonce ||
        payload['sub'] != user) {
      throw const FormatException('Unexpected Apple response');
    }
    return GoogleProfile(id: user, email: '', idToken: token);
  }
}

class AppleSessionStore implements SessionStore {
  AppleSessionStore(this.storage);
  final SessionStore storage;
  @override
  Future<void> write(String account, String token) =>
      throw StateError('Apple user required');
  Future<void> save(String account, String token, String user) async {
    await storage.write(account, jsonEncode({'user': user, 'session': token}));
    currentUser = user;
  }

  @override
  Future<void> delete(String account) => storage.delete(account);
  Future<bool?> authorized(String user) async {
    try {
      return await _channel
          .invokeMethod<bool>('authorized', user)
          .timeout(const Duration(seconds: 8));
    } on Exception {
      return null;
    }
  }

  String? currentUser;
  @override
  Future<String?> read(String account) async {
    final raw = await storage.read(account);
    if (raw == null) return null;
    try {
      final record = jsonDecode(raw);
      if (record is! Map ||
          record['user'] is! String ||
          record['session'] is! String) {
        return null;
      }
      final user = record['user'] as String;
      final ok = await authorized(user);
      if (ok == false) {
        await delete(account);
        return null;
      }
      if (ok != true) return null;
      currentUser = user;
      return record['session'] as String;
    } on Exception {
      return null;
    }
  }
}
