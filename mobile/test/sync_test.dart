import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:gongbu_mobile/sync_api.dart';
import 'package:gongbu_mobile/sync_service.dart';

import 'study_test.dart' show MemoryStorage;
import 'sync_fake.dart';

class Phone {
  Phone(this.c, this.sync, this.storage, this.keys);
  final StudyController c;
  final SyncService sync;
  final MemoryStorage storage;
  final MemorySessions keys;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late FakeSyncServer server;
  setUpAll(() async => bank = await QuestionBank.load());
  setUp(() => server = FakeSyncServer());

  Future<Phone> phone({MemoryStorage? storage, MemorySessions? keys}) async {
    final disk = storage ?? MemoryStorage();
    final secrets = keys ?? MemorySessions();
    final c = await StudyController.load(disk, bank);
    final sync = SyncService(api: server, sessions: secrets);
    addTearDown(sync.dispose);
    await sync.attach(c);
    return Phone(c, sync, disk, secrets);
  }

  List<Question> some(int n) =>
      bank.questions.where((q) => q.key.isNotEmpty).take(n).toList();
  Future<void> solve(StudyController c, Question q, {bool right = true}) async {
    await c.start([q]);
    final wrong = q.key.first == 0 ? 1 : 0;
    await c.answer(q, right ? q.key.first : wrong, 'sure');
  }

  test(
    'a second phone receives reviews, stars, papers, settings and mock scores',
    () async {
      final a = await phone();
      expect(await a.sync.connect('kim'), isTrue);
      final q = some(2);
      await solve(a.c, q[0]);
      await a.c.star(q[1].id);
      await a.c.savePaper(bank.papers.first, true);
      await a.c.configureExam(bank.tracks.first['id'] as String, [
        bank.tracks.first['source'] is String
            ? bank.tracks.first['source'] as String
            : 'national',
      ]);
      await a.c.change((s) => s['settings']['name'] = '홍길동');
      final exam = buildTimedExams(bank).firstWhere((e) => e.available);
      await a.c.startMock(exam);
      await a.c.finishMock();
      expect(await a.sync.sync(), isTrue);
      expect(a.sync.pending, 0);
      expect(server.requests.join(), isNot(contains('홍길동')));

      final b = await phone();
      expect(await b.sync.connect('kim'), isTrue);
      expect(b.c.progress[q[0].id], a.c.progress[q[0].id]);
      expect(b.c.bookmarks, [q[1].id]);
      expect(b.c.paperSaved(bank.papers.first), isTrue);
      expect(b.c.examConfigured, isTrue);
      expect(
        b.c.mockSummaries.single['score'],
        a.c.mockHistory.single['score'],
      );
      expect(b.c.attempts, isEmpty);
      // And back: a removed star disappears on the first phone.
      await b.c.star(q[1].id);
      await b.sync.sync();
      await a.sync.sync();
      expect(a.c.bookmarks, isEmpty);
    },
  );

  test(
    'two offline phones agree on the later answer whichever syncs first',
    () async {
      for (final laterFirst in [true, false]) {
        server = FakeSyncServer();
        final a = await phone();
        final b = await phone();
        await a.sync.connect('kim');
        await b.sync.connect('kim');
        final q = some(1).single;
        await solve(a.c, q);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await solve(b.c, q, right: false);
        for (final p in laterFirst ? [b, a, b] : [a, b, a]) {
          expect(await p.sync.sync(), isTrue);
        }
        expect(studyDays(a.c.state).values.single.total, 2);
        expect(studyDays(b.c.state).values.single.correct, 1);
        expect(a.c.progress[q.id]['correct'], isFalse);
        expect(a.c.progress[q.id], b.c.progress[q.id]);
      }
    },
  );

  test(
    'a lost reply is retried without losing or repeating anything',
    () async {
      final a = await phone();
      await a.sync.connect('kim');
      await solve(a.c, some(1).single);
      server.loseReply = true;
      expect(await a.sync.sync(), isFalse);
      expect(a.sync.status, SyncStatus.waiting);
      expect(a.sync.problem, SyncProblem.network);
      expect(a.sync.pending, 3, reason: 'review, points and daily summary');
      expect(await a.sync.sync(), isTrue);
      expect(a.sync.pending, 0);
      expect(server.accounts.values.single.rows, hasLength(3));
    },
  );

  test(
    'points of two phones add up and the same question counts once',
    () async {
      final a = await phone();
      final b = await phone();
      await a.sync.connect('kim');
      await b.sync.connect('kim');
      final q = some(3);
      await solve(a.c, q[0]);
      await solve(a.c, q[1]);
      await solve(b.c, q[1]);
      await solve(b.c, q[2]);
      expect([a.c.points, b.c.points], [2, 2]);
      for (final p in [a, b, a]) {
        expect(await p.sync.sync(), isTrue);
        expect(p.sync.pending, 0);
      }
      for (final p in [a, b]) {
        expect(p.c.points, 3);
        expect(p.c.pointsInWeek(DateTime.now()), 3);
        expect(p.c.earnedPoint(p.c.attempts.last as Map), isTrue);
      }
      // Already earned on the other phone today.
      await solve(a.c, q[2]);
      expect(a.c.points, 3);
      expect(a.c.earnedPoint(a.c.attempts.last as Map), isFalse);
      // Nothing keeps travelling once both agree.
      await a.sync.sync();
      final before = server.accounts.values.single.seq;
      await b.sync.sync();
      await a.sync.sync();
      expect(server.accounts.values.single.seq, before);
      // A new phone gets the total although answers stay on their phones.
      final c = await phone();
      await c.sync.connect('kim');
      expect(c.c.attempts, isEmpty);
      expect(c.c.points, 3);
      final reopened = await StudyController.load(c.storage, bank);
      expect(reopened.points, 3);
    },
  );

  test('a point earned while a reply is on its way is not lost', () async {
    final a = await phone();
    final b = await phone();
    await a.sync.connect('kim');
    await b.sync.connect('kim');
    final q = some(3);
    await solve(b.c, q[0]);
    await b.sync.sync();
    await solve(a.c, q[1]);
    final gate = Completer<void>();
    server.onSync = () => gate.future;
    final running = a.sync.sync();
    await Future<void>.delayed(Duration.zero);
    await solve(a.c, q[2]);
    gate.complete();
    expect(await running, isTrue);
    server.onSync = null;
    expect(a.c.points, 3);
    expect(a.sync.pending, greaterThan(0));
    await a.sync.sync();
    await b.sync.sync();
    expect([a.c.points, b.c.points], [3, 3]);
  });

  test(
    'replacing records with an old backup keeps the account points',
    () async {
      final a = await phone();
      await a.sync.connect('kim');
      final q = some(2);
      final empty = jsonEncode(a.c.state);
      await solve(a.c, q[0]);
      await a.sync.sync();
      await a.c.restore(empty);
      expect(a.c.attempts, isEmpty);
      expect(a.c.points, 1);
      expect(await a.sync.sync(), isTrue);
      await solve(a.c, q[1]);
      expect(await a.sync.sync(), isTrue);
      expect(a.c.points, 2);
    },
  );

  test('guest points join the account without counting twice', () async {
    final first = await phone();
    await first.sync.connect('kim');
    final q = some(2);
    await solve(first.c, q[0]);
    await first.sync.sync();
    final p = await phone();
    await solve(p.c, q[0]);
    await solve(p.c, q[1]);
    await p.sync.connect('kim');
    expect(p.c.points, 1);
    expect(await p.sync.mergeGuest(), isTrue);
    expect(p.c.points, 2);
    await first.sync.sync();
    expect(first.c.points, 2);
  });

  test(
    'a pinned paper resumes at its position without transferring answers',
    () async {
      final a = await phone(), b = await phone();
      await a.sync.connect('kim');
      final paper = bank.papers.firstWhere(
        (p) => p.questions.length > 1 && p.first.key.isNotEmpty,
      );
      await a.c.openPaper(paper);
      await a.c.pinPaper(paper, true);
      final q = paper.first;
      await a.c.answer(q, q.key.first == 0 ? 1 : 0, 'unsure');
      await a.c.next();
      expect(await a.sync.sync(), isTrue);
      expect(await b.sync.connect('kim'), isTrue);
      expect(b.c.paperPinned(paper), isTrue);
      expect(b.c.paperCheckpoint(paper)!['index'], 1);
      expect(b.c.progress[q.id]['wrongCount'], 1);
      expect(b.c.attempts, isEmpty);
      expect(server.requests.join(), isNot(contains('"answer"')));
      await b.c.openPaper(paper);
      expect(b.c.session!['index'], 1);
      expect(b.c.session!['answers'], isEmpty);
      await b.c.pinPaper(paper, false);
      await b.c.openPaper(paper, restart: true);
      await b.sync.sync();
      await a.sync.sync();
      expect(a.c.paperPinned(paper), isFalse);
      expect(a.c.paperCheckpoint(paper)!['index'], 0);
      expect(a.c.attempts, hasLength(1));
    },
  );

  test('thousands of items go up and come down in parts', () async {
    server.pageSize = 700;
    final a = await phone();
    await a.sync.connect('kim');
    final ids = bank.questions.take(1800).map((q) => q.id).toList();
    await a.c.change((s) => s['bookmarks'] = ids);
    expect(await a.sync.sync(), isTrue);
    expect(a.sync.pending, 0);
    final b = await phone();
    expect(await b.sync.connect('kim'), isTrue);
    expect(b.c.bookmarks.toSet(), ids.toSet());
  });

  test('an answer given while a request runs is kept and sent later', () async {
    final a = await phone();
    await a.sync.connect('kim');
    final q = some(2);
    await a.c.star(q[0].id);
    final gate = Completer<void>();
    server.onSync = () => gate.future;
    final running = a.sync.sync();
    await Future<void>.delayed(Duration.zero);
    await a.c.star(q[1].id);
    expect(identical(a.sync.sync(), running), isTrue);
    gate.complete();
    expect(await running, isTrue);
    expect(a.sync.pending, 1);
    server.onSync = null;
    await a.sync.sync();
    expect(server.accounts.values.single.rows, hasLength(2));
  });

  test(
    'guest records join only on request and never reach a second account',
    () async {
      final a = await phone();
      final q = some(3);
      await solve(a.c, q[0]);
      await a.sync.connect('kim');
      expect(server.accounts[FakeSyncServer.idOf('kim')]!.rows, isEmpty);
      expect(a.c.guestHasRecords, isTrue);
      await a.sync.mergeGuest();
      final today = dayKey(DateTime.now());
      expect(server.accounts[FakeSyncServer.idOf('kim')]!.rows.keys.toSet(), {
        'review:${q[0].id}',
        'points:$today',
        'day:${dayBuckets(a.c.state).keys.single}',
      });
      await a.sync.disconnect();
      expect(a.keys.tokens, isEmpty);
      expect(server.sessions, isEmpty);
      // Study while signed out still belongs to the first account.
      await a.c.star(q[1].id);
      expect(await a.sync.sync(), isFalse);
      await a.sync.connect('lee');
      expect(a.c.progress, isEmpty);
      expect(a.c.guestHasRecords, isFalse);
      await a.c.star(q[2].id);
      await a.sync.disconnect();
      expect(server.accounts[FakeSyncServer.idOf('lee')]!.rows.keys, [
        'star:${q[2].id}',
      ]);
      await a.sync.connect('kim');
      expect(server.accounts[FakeSyncServer.idOf('kim')]!.rows.keys.toSet(), {
        'review:${q[0].id}',
        'points:$today',
        'day:${dayBuckets(a.c.state).keys.single}',
        'star:${q[1].id}',
      });
    },
  );

  test(
    'a failed sign-in leaves the previous records and state alone',
    () async {
      final a = await phone();
      await a.c.star(some(1).single.id);
      server.failure = SyncProblem.network;
      await expectLater(a.sync.connect('kim'), throwsA(isA<SyncException>()));
      expect(a.sync.status, SyncStatus.signedOut);
      expect(a.sync.active, isFalse);
      expect(a.c.account, isNull);
      expect(a.c.bookmarks, hasLength(1));
      expect(a.keys.tokens, isEmpty);
    },
  );

  test('signing out during a slow request ignores its reply', () async {
    final a = await phone();
    await a.sync.connect('kim');
    final gate = Completer<void>();
    server.onSync = () => gate.future;
    final running = a.sync.sync();
    await a.sync.disconnect();
    expect(a.sync.status, SyncStatus.signedOut);
    server.onSync = null;
    await a.sync.connect('lee');
    gate.complete();
    expect(await running, isFalse);
    expect(a.c.account, FakeSyncServer.idOf('lee'));
    expect(a.sync.status, SyncStatus.ready);
  });

  test('an ended session asks for a new login and then continues', () async {
    final a = await phone();
    await a.sync.connect('kim');
    await a.c.star(some(1).single.id);
    server.sessions.clear();
    expect(await a.sync.sync(), isFalse);
    expect(a.sync.status, SyncStatus.needsLogin);
    expect(a.sync.active, isTrue);
    expect(a.keys.tokens, isEmpty);
    expect(a.c.bookmarks, hasLength(1));
    expect(await a.sync.connect('kim'), isTrue);
    expect(server.accounts.values.single.rows, hasLength(1));
  });

  test(
    'deleting the account clears the server; another phone can start it again',
    () async {
      final a = await phone();
      final b = await phone();
      await a.sync.connect('kim');
      await b.sync.connect('kim');
      final id = some(1).single.id;
      await a.c.star(id);
      await a.sync.sync();
      await b.sync.sync();
      server.failure = SyncProblem.network;
      await expectLater(
        a.sync.deleteAccount(keepRecords: true),
        throwsA(isA<SyncException>()),
      );
      expect(a.sync.connected, isTrue);
      server.failure = null;
      await a.sync.deleteAccount(keepRecords: true);
      expect(server.accounts, isEmpty);
      expect(a.c.account, isNull);
      expect(a.c.bookmarks, [id]);
      expect(a.keys.tokens, isEmpty);
      expect(await b.sync.sync(), isFalse);
      expect(b.sync.status, SyncStatus.needsLogin);
      // Same person signs in again: the old position is unknown to the server.
      expect(await b.sync.connect('kim'), isTrue);
      expect(server.accounts.values.single.rows.keys, ['star:$id']);
    },
  );

  test('a restart keeps the session and unsent changes', () async {
    final a = await phone();
    await a.sync.connect('kim');
    server.failure = SyncProblem.network;
    await a.c.star(some(1).single.id);
    await a.sync.sync();
    server.failure = null;
    final again = SyncService(api: server, sessions: a.keys);
    addTearDown(again.dispose);
    final c = await StudyController.load(a.storage, bank);
    await again.attach(c);
    expect(again.connected, isTrue);
    await again.sync();
    expect(again.pending, 0);
    expect(server.accounts.values.single.rows, hasLength(1));
  });

  test('without a server address nothing is attached or contacted', () async {
    final keys = MemorySessions();
    final sync = SyncService(sessions: keys);
    final c = await StudyController.load(MemoryStorage(), bank);
    await sync.attach(c);
    await c.star(some(1).single.id);
    sync
      ..onForeground()
      ..onBackground();
    await sync.disconnect();
    expect(sync.enabled, isFalse);
    expect(sync.active, isFalse);
    expect(await sync.sync(), isFalse);
    sync.dispose();
    expect(syncApiUrl, isEmpty);
    expect(
      () => HttpSyncApi(Uri.parse('http://example.com')),
      throwsArgumentError,
    );
  });

  test('uploads batch core edits during study, at most every five minutes, and slow down on failure', () {
    fakeAsync((time) {
      late StudyController c;
      final start = DateTime(2026, 12, 30, 9);
      final sync = SyncService(
        api: server,
        sessions: MemorySessions(),
        clock: () => start.add(time.elapsed),
      );
      StudyController.load(MemoryStorage(), bank).then((v) => c = v);
      time.flushMicrotasks();
      sync.attach(c);
      sync.connect('kim');
      time.flushMicrotasks();
      expect(server.requests, hasLength(1));
      final q = some(1).single;
      c.start([q]);
      time.flushMicrotasks();
      c.change((s) => (s['bookmarks'] as List).add(q.id));
      time.elapse(const Duration(minutes: 4));
      expect(server.requests, hasLength(1), reason: 'not after every change');
      time.elapse(const Duration(minutes: 1));
      expect(
        server.requests,
        hasLength(2),
        reason: 'a bookmark syncs without finishing the set',
      );
      c.next();
      time.flushMicrotasks();
      expect(
        server.requests,
        hasLength(2),
        reason: 'no duplicate request when finishing',
      );
      c.start([q]);
      time.flushMicrotasks();
      c.star(q.id);
      time.flushMicrotasks();
      c.next();
      time.elapse(const Duration(minutes: 4));
      expect(server.requests, hasLength(2));
      server.failure = SyncProblem.network;
      time.elapse(const Duration(minutes: 1));
      expect(server.requests, hasLength(3));
      time.elapse(const Duration(minutes: 1));
      expect(server.requests, hasLength(4));
      time.elapse(const Duration(minutes: 4));
      expect(server.requests, hasLength(4));
      time.elapse(const Duration(minutes: 1));
      expect(server.requests, hasLength(5));
      server.failure = null;
      sync.onBackground();
      time.flushMicrotasks();
      expect(server.requests, hasLength(6), reason: 'leaving the app');
      expect(sync.pending, 0);
      sync.onForeground();
      time.elapse(const Duration(minutes: 9));
      sync.onForeground();
      time.flushMicrotasks();
      expect(server.requests, hasLength(6));
      time.elapse(const Duration(minutes: 2));
      sync.onForeground();
      time.flushMicrotasks();
      expect(server.requests, hasLength(7), reason: 'look for other phones');
      sync.dispose();
      time.elapse(const Duration(days: 1));
      expect(server.requests, hasLength(7));
    });
  });
}
