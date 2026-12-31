import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'sync_items.dart';

/// Empty until a server is chosen for a build. Without it the app has no sync
/// and never opens a connection: --dart-define=SYNC_API_URL=https://...
const syncApiUrl = String.fromEnvironment('SYNC_API_URL');

enum SyncProblem { network, server, login, restart, limit, refused }

String syncProblemText(SyncProblem problem) => switch (problem) {
  SyncProblem.network => '인터넷에 연결되면 다시 시도할게요. 기록은 이 기기에 저장되어 있어요.',
  SyncProblem.server ||
  SyncProblem.restart => '서버에 연결하지 못했어요. 잠시 후 다시 시도할게요. 기록은 이 기기에 저장되어 있어요.',
  SyncProblem.login => '로그인이 만료됐어요. 다시 로그인하면 이어서 동기화해요.',
  SyncProblem.limit => '오늘 동기화할 수 있는 양을 넘었어요. 내일 이어서 동기화해요.',
  SyncProblem.refused => '일부 기록을 동기화하지 못했어요. 기록은 이 기기에 저장되어 있어요.',
};

class SyncException implements Exception {
  const SyncException(this.problem);
  final SyncProblem problem;
  @override
  String toString() => 'SyncException(${problem.name})';
}

class SyncSession {
  const SyncSession(this.account, this.token);
  final String account;
  final String token;
}

class SyncReply {
  const SyncReply({
    required this.account,
    required this.generation,
    required this.cursor,
    required this.more,
    required this.items,
  });
  final String account;
  final String generation;
  final int cursor;
  final bool more;
  final List<SyncItem> items;
}

abstract class SyncApi {
  Future<SyncSession> openSession(String idToken);
  Future<SyncReply> sync(
    String token, {
    required int cursor,
    required String? generation,
    required List<SyncItem> items,
  });
  Future<void> closeSession(String token);
  Future<void> deleteAccount(String token, String account);
}

class HttpSyncApi implements SyncApi {
  HttpSyncApi(this.base) {
    // Plain http is for a server running on the developer's own computer.
    final local = ['localhost', '127.0.0.1'].contains(base.host);
    if (base.host.isEmpty ||
        base.scheme != 'https' && !(local && base.scheme == 'http')) {
      throw ArgumentError('SYNC_API_URL must be an https address');
    }
  }
  final Uri base;
  static const _limit = 8 * 1024 * 1024;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);

  Future<Map<String, dynamic>> _post(
    String path,
    String token, [
    Object body = const {},
  ]) async {
    try {
      return await _send(
        path,
        token,
        body,
      ).timeout(const Duration(seconds: 30));
    } on SyncException {
      rethrow;
    } on FormatException {
      throw const SyncException(SyncProblem.server);
    } on TypeError {
      throw const SyncException(SyncProblem.server);
    } catch (_) {
      // Offline, timed out, or the connection was cut. Never show details: they
      // can contain the address and headers.
      throw const SyncException(SyncProblem.network);
    }
  }

  // Check the protocol once per client. An old server would reject a mixed batch.
  bool _supportsCore = false;
  Future<Map<String, dynamic>> _send(
    String path,
    String token,
    Object body,
  ) async {
    if (path == '/v1/sync' && !_supportsCore) {
      final check = await _client.getUrl(base.resolve('/v1/config'));
      check.followRedirects = false;
      final config = await _read(await check.close());
      final version = config['sync']?['schemaVersion'];
      if (version is! int || version < 3) {
        throw const SyncException(SyncProblem.server);
      }
      _supportsCore = true;
    }
    final request = await _client.postUrl(base.resolve(path));
    request
      ..followRedirects = false
      ..headers.contentType = ContentType.json
      ..headers.set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..add(utf8.encode(jsonEncode(body)));
    return _read(await request.close());
  }

  Future<Map<String, dynamic>> _read(HttpClientResponse response) async {
    final bytes = <int>[];
    await for (final part in response) {
      bytes.addAll(part);
      if (bytes.length > _limit) throw const FormatException('Reply too large');
    }
    if (response.statusCode != 200) {
      throw SyncException(switch (response.statusCode) {
        401 => SyncProblem.login,
        409 => SyncProblem.restart,
        429 => SyncProblem.limit,
        400 || 413 || 415 => SyncProblem.refused,
        _ => SyncProblem.server,
      });
    }
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }

  @override
  Future<SyncSession> openSession(String idToken) async {
    final reply = await _post('/v1/session', idToken);
    final account = reply['account'];
    final token = reply['token'];
    if (account is! String || token is! String || token.isEmpty) {
      throw const SyncException(SyncProblem.server);
    }
    return SyncSession(account, token);
  }

  @override
  Future<SyncReply> sync(
    String token, {
    required int cursor,
    required String? generation,
    required List<SyncItem> items,
  }) async {
    final reply = await _post('/v1/sync', token, {
      'cursor': cursor,
      'generation': generation,
      'items': items,
    });
    try {
      return SyncReply(
        account: reply['account'] as String,
        generation: reply['generation'] as String,
        cursor: reply['cursor'] as int,
        more: reply['more'] as bool,
        items: [
          for (final row in reply['items'] as List)
            // A newer app may store kinds this version does not know.
            if (validSyncValue(row['item'] as String, row['value']))
              SyncItem(
                row['item'] as String,
                row['value'],
                row['changedAt'] as int,
              ),
        ],
      );
    } on TypeError {
      throw const SyncException(SyncProblem.server);
    }
  }

  @override
  Future<void> closeSession(String token) => _post('/v1/session/end', token);

  @override
  Future<void> deleteAccount(String token, String account) => _post(
    '/v1/account/delete',
    token,
    {'account': account, 'confirm': 'DELETE'},
  );
}

/// Keeps the app session in the Keychain or Android Keystore, never in the
/// study database or a backup file.
abstract class SessionStore {
  Future<String?> read(String account);
  Future<void> write(String account, String token);
  Future<void> delete(String account);
}

class SecureSessionStore implements SessionStore {
  static const _storage = FlutterSecureStorage(
    // Do not move the session to another phone through a device backup.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  String _key(String account) => 'sync_session_$account';

  @override
  Future<String?> read(String account) async {
    try {
      return await _storage.read(key: _key(account));
    } catch (_) {
      // A restored phone cannot open the old key. Signing in again fixes it.
      return null;
    }
  }

  @override
  Future<void> write(String account, String token) =>
      _storage.write(key: _key(account), value: token);

  @override
  Future<void> delete(String account) => _storage.delete(key: _key(account));
}
