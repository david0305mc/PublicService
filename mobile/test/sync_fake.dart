import 'dart:convert';

import 'package:gongbu_mobile/study.dart';
import 'package:gongbu_mobile/sync_api.dart';

class MemorySessions implements SessionStore {
  final tokens = <String, String>{};
  @override
  Future<String?> read(String account) async => tokens[account];
  @override
  Future<void> write(String account, String token) async =>
      tokens[account] = token;
  @override
  Future<void> delete(String account) async => tokens.remove(account);
}

class _Account {
  _Account(this.generation);
  final String generation;
  int seq = 0;
  final rows = <String, (SyncItem, int)>{};
}

/// The rules of backend/src in memory. The login token names the learner.
class FakeSyncServer implements SyncApi {
  final accounts = <String, _Account>{};
  final sessions = <String, String>{};
  final requests = <String>[];
  int pageSize = 1000;
  int _next = 0;
  SyncProblem? failure;

  /// Fails after the server has stored the changes, like a lost reply.
  bool loseReply = false;
  Future<void> Function()? onSync;

  static String idOf(String name) =>
      name.codeUnits.map((c) => c.toRadixString(16)).join().padRight(64, '0');

  @override
  Future<SyncSession> openSession(String idToken) async {
    if (failure != null) throw SyncException(failure!);
    final id = idOf(idToken);
    accounts.putIfAbsent(id, () => _Account('g${_next++}'));
    final token = 'session-${_next++}';
    sessions[token] = id;
    return SyncSession(id, token);
  }

  @override
  Future<SyncReply> sync(
    String token, {
    required int cursor,
    required String? generation,
    required List<SyncItem> items,
  }) async {
    requests.add(jsonEncode(items));
    await onSync?.call();
    if (failure != null) throw SyncException(failure!);
    final id = sessions[token];
    final account = accounts[id];
    if (id == null || account == null) {
      throw const SyncException(SyncProblem.login);
    }
    if (generation != null &&
        (generation != account.generation || cursor > account.seq)) {
      throw const SyncException(SyncProblem.restart);
    }
    if (items.length > 500 ||
        items.any((i) => !validSyncValue(i.item, i.value))) {
      throw const SyncException(SyncProblem.refused);
    }
    if (items.isNotEmpty) account.seq++;
    for (final i in items) {
      final old = account.rows[i.item];
      if (old != null && i.item.startsWith('points:')) {
        final had = (old.$1.value as List).cast<String>();
        final all = {...had, ...(i.value as List).cast<String>()}.toList()
          ..sort();
        if (all.length > had.length) {
          final at = i.changedAt > old.$1.changedAt
              ? i.changedAt
              : old.$1.changedAt;
          account.rows[i.item] = (SyncItem(i.item, all, at), account.seq);
        }
        continue;
      }
      if (old == null || i.changedAt > old.$1.changedAt) {
        account.rows[i.item] = (i, account.seq);
      }
    }
    if (loseReply) {
      loseReply = false;
      throw const SyncException(SyncProblem.network);
    }
    final fresh = account.rows.values.where((r) => r.$2 > cursor).toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
    final more = fresh.length > pageSize;
    final page = more
        ? fresh.where((r) => r.$2 < fresh[pageSize].$2).toList()
        : fresh;
    return SyncReply(
      account: id,
      generation: account.generation,
      cursor: more ? page.last.$2 : account.seq,
      more: more,
      items: [
        for (final r in page)
          SyncItem(
            r.$1.item,
            jsonDecode(jsonEncode(r.$1.value)),
            r.$1.changedAt,
          ),
      ],
    );
  }

  @override
  Future<void> closeSession(String token) async => sessions.remove(token);

  @override
  Future<void> deleteAccount(String token, String account) async {
    if (failure != null) throw SyncException(failure!);
    if (sessions[token] != account) {
      throw const SyncException(SyncProblem.login);
    }
    accounts.remove(account);
    sessions.removeWhere((_, id) => id == account);
  }
}
