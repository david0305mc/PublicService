import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import 'study.dart';

import 'apple_account.dart';
import 'sync_api.dart';

enum SyncStatus { signedOut, ready, syncing, waiting, needsLogin, failed }

/// Decides when to talk to the server. Study always works from the phone; no
/// method here may block or fail an answer.
class SyncService extends ChangeNotifier {
  SyncService({this.api, SessionStore? sessions, DateTime Function()? clock})
    : sessions = sessions ?? SecureSessionStore(),
      _now = clock ?? DateTime.now;

  factory SyncService.fromBuild() {
    final url = syncApiUrl.isEmpty && Platform.isIOS
        ? 'https://gongbu-api.cloudflare-control-room.workers.dev'
        : syncApiUrl;
    return SyncService(
      api: url.isEmpty ? null : HttpSyncApi(Uri.parse(url)),
      sessions: Platform.isIOS ? AppleSessionStore(SecureSessionStore()) : null,
    );
  }

  final SyncApi? api;
  final SessionStore sessions;
  final DateTime Function() _now;

  static const interval = Duration(minutes: 5);
  static const refreshAfter = Duration(minutes: 10);
  static const retries = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
  ];

  StudyController? _controller;
  SyncStatus status = SyncStatus.signedOut;
  SyncProblem? problem;
  bool restoring = false;
  String? _token;
  Future<bool>? _running;
  Timer? _timer;
  DateTime? _lastAttempt;
  int _failures = 0;
  int _epoch = 0;
  bool _disposed = false;

  bool get enabled => api != null;
  bool get connected => _token != null;

  /// An account is in use, even if its login has to be renewed.
  bool get active => connected || status == SyncStatus.needsLogin;

  /// The account was just opened and its first records are on their way.
  bool get receiving =>
      connected && lastSyncedAt == null && status == SyncStatus.syncing;
  int? get lastSyncedAt => _controller?.position.syncedAt;
  int get pending => _controller?.pendingCount ?? 0;

  void _set(SyncStatus value, [SyncProblem? why]) {
    status = value;
    problem = why;
    if (!_disposed) notifyListeners();
  }

  /// Called once the study records are open.
  Future<void> attach(StudyController controller) async {
    if (!enabled || identical(_controller, controller)) return;
    _controller?.removeListener(_watch);
    _controller = controller..addListener(_watch);
    final account = controller.account;
    if (account == null) return;
    restoring = true;
    notifyListeners();
    final epoch = _epoch;
    final token = await sessions.read(account);
    if (_disposed) return;
    restoring = false;
    // A sign-in may have finished while the key store was opening.
    if (epoch != _epoch) return;
    _token = token;
    _set(token == null ? SyncStatus.signedOut : SyncStatus.ready);
    if (connected) onForeground();
  }

  // Batch all core changes, including a single bookmark or goal change.
  // A running exchange schedules its own follow-up. Respect retry backoff.
  void _watch() {
    if (pending > 0 &&
        _running == null &&
        !(_timer?.isActive ?? false) &&
        status == SyncStatus.ready) {
      _schedule();
    }
    notifyListeners();
  }

  Future<bool> checkAppleRevocation() async {
    final store = sessions;
    if (!connected || store is! AppleSessionStore) return false;
    final user = store.currentUser;
    final epoch = _epoch;
    if (user == null ||
        await store.authorized(user) != false ||
        _disposed ||
        epoch != _epoch ||
        !connected) {
      return false;
    }
    final token = _token!;
    _stop();
    _set(SyncStatus.needsLogin, SyncProblem.login);
    unawaited(api!.closeSession(token).catchError((Object _) {}));
    final account = _controller?.account;
    if (account != null) {
      try {
        await store.delete(account);
      } on Exception {
        // Launch also checks Apple credentials before restoring.
      }
    }
    return true;
  }

  void onForeground() {
    if (!connected) return;
    final last = lastSyncedAt;
    if (pending > 0 ||
        last == null ||
        _now().millisecondsSinceEpoch - last > refreshAfter.inMilliseconds) {
      _schedule();
    }
  }

  /// The system may stop the app at any time after this. Whatever is not sent
  /// stays marked and goes out on the next start.
  void onBackground() {
    _timer?.cancel();
    if (connected && pending > 0) unawaited(sync());
  }

  void _schedule([Duration? delay]) {
    if (!connected || _disposed) return;
    final last = _lastAttempt;
    final wait =
        delay ??
        (last == null ? Duration.zero : interval - _now().difference(last));
    _timer?.cancel();
    if (wait <= Duration.zero) {
      unawaited(sync());
    } else {
      _timer = Timer(wait, () => unawaited(sync()));
    }
  }

  /// Exchanges changes until both sides match. Returns whether that worked.
  Future<bool> sync() {
    final current = _running;
    if (current != null) return current;
    late final Future<bool> run;
    run = _sync().whenComplete(() {
      // Signing out may already have made room for the next account's run.
      if (identical(_running, run)) _running = null;
    });
    return _running = run;
  }

  Future<bool> _sync() async {
    final c = _controller;
    final token = _token;
    final account = c?.account;
    if (c == null || token == null || account == null) return false;
    final epoch = _epoch;
    _timer?.cancel();
    _lastAttempt = _now();
    _set(SyncStatus.syncing);
    try {
      var restarted = false;
      // Enough for every question many times over; only a faulty server can
      // reach it.
      for (var round = 0; ; round++) {
        if (round == 500) throw const SyncException(SyncProblem.server);
        final sent = c.changedItems(500);
        final SyncReply reply;
        try {
          reply = await api!.sync(
            token,
            cursor: c.position.cursor,
            generation: c.position.generation,
            items: sent,
          );
        } on SyncException catch (error) {
          if (error.problem != SyncProblem.restart || restarted) rethrow;
          restarted = true;
          if (epoch != _epoch) return false;
          await c.restartSync(account);
          continue;
        }
        // Signed out or switched while waiting: drop the reply.
        if (epoch != _epoch) return false;
        if (reply.account != account) {
          throw const SyncException(SyncProblem.server);
        }
        final done = !reply.more && sent.length < 500;
        await c.applySync(
          owner: account,
          sent: sent,
          received: reply.items,
          next: SyncPosition(
            cursor: reply.cursor,
            generation: reply.generation,
            syncedAt: done
                ? _now().millisecondsSinceEpoch
                : c.position.syncedAt,
          ),
        );
        if (epoch != _epoch) return false;
        if (done) break;
      }
      _failures = 0;
      _set(SyncStatus.ready);
      // Answers given during the exchange follow after the usual pause.
      if (pending > 0) _schedule(interval);
      return true;
    } catch (error) {
      if (epoch != _epoch) return false;
      final why = error is SyncException ? error.problem : SyncProblem.refused;
      switch (why) {
        case SyncProblem.login:
          _token = null;
          _set(SyncStatus.needsLogin, why);
          try {
            await sessions.delete(account);
          } catch (_) {
            // The server refuses this token anyway.
          }
        case SyncProblem.network || SyncProblem.server || SyncProblem.restart:
          _set(SyncStatus.waiting, why);
          _schedule(retries[_failures.clamp(0, retries.length - 1)]);
          _failures++;
        case SyncProblem.limit || SyncProblem.refused:
          // Asking again right away cannot help.
          _set(SyncStatus.failed, why);
      }
      return false;
    }
  }

  // Ends all work for the current session. A running request is not awaited;
  // its reply is ignored because the epoch has moved on.
  void _stop() {
    _epoch++;
    _timer?.cancel();
    _token = null;
    _failures = 0;
    _lastAttempt = null;
    _running = null;
  }

  /// Opens the account behind a fresh Google or Apple login and returns whether
  /// its records have arrived. Throws if the account could not be opened: the
  /// caller must then undo the login, so study never continues in the records
  /// of whoever used this phone before. Guest records are not touched; see
  /// [mergeGuest].
  Future<bool> connect(String idToken, {String? appleUser}) async {
    final c = _controller!;
    final before = status == SyncStatus.needsLogin
        ? SyncStatus.needsLogin
        : SyncStatus.signedOut;
    _stop();
    final epoch = _epoch;
    _set(SyncStatus.syncing);
    try {
      final session = await api!.openSession(idToken);
      if (epoch != _epoch) throw const SyncException(SyncProblem.login);
      final store = sessions;
      if (store is AppleSessionStore) {
        if (appleUser == null || appleUser.isEmpty) {
          throw const SyncException(SyncProblem.login);
        }
        await store.save(session.account, session.token, appleUser);
      } else {
        await store.write(session.account, session.token);
      }
      await c.openAccount(session.account);
      if (epoch != _epoch) throw const SyncException(SyncProblem.login);
      _token = session.token;
    } catch (_) {
      if (epoch == _epoch) _set(before);
      rethrow;
    }
    return sync();
  }

  Future<bool> mergeGuest() async {
    await _controller!.mergeGuest();
    return sync();
  }

  /// Signs out. Unsent changes get one short chance to leave the phone.
  Future<void> disconnect() async {
    final c = _controller;
    if (!enabled || c == null) return;
    final token = _token;
    if (token != null && pending > 0) {
      await sync().timeout(const Duration(seconds: 8), onTimeout: () => false);
    }
    _stop();
    final account = c.account;
    if (account != null) await sessions.delete(account);
    if (token != null) {
      unawaited(api!.closeSession(token).catchError((Object _) {}));
    }
    await c.closeAccount();
    _set(SyncStatus.signedOut);
  }

  /// Deletes the account on the server first. If that fails nothing changes.
  Future<void> deleteAccount({required bool keepRecords}) async {
    final c = _controller!;
    final token = _token;
    final account = c.account;
    if (token == null || account == null) {
      throw const SyncException(SyncProblem.login);
    }
    await api!.deleteAccount(token, account);
    _stop();
    await c.removeAccount(keepRecords: keepRecords);
    _set(SyncStatus.signedOut);
    try {
      await sessions.delete(account);
    } catch (_) {
      // The deleted account's token is already worthless.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _timer?.cancel();
    _controller?.removeListener(_watch);
    super.dispose();
  }
}

class SyncScope extends InheritedNotifier<SyncService> {
  const SyncScope({super.key, required SyncService sync, required super.child})
    : super(notifier: sync);
  static SyncService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SyncScope>()?.notifier;
}
