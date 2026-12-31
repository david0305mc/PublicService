import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final accountA = 'a' * 64;
final accountB = 'b' * 64;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  late Directory directory;
  late SqliteStudyStorage storage;
  setUpAll(() async {
    sqfliteFfiInit();
    bank = await QuestionBank.load();
  });
  Future<SqliteStudyStorage> open() => SqliteStudyStorage.open(
    factory: databaseFactoryFfi,
    path: '${directory.path}/study.db',
  );
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('gongbu-account-');
    storage = await open();
  });
  tearDown(() async {
    await storage.database.close();
    await directory.delete(recursive: true);
  });
  Future<StudyController> reload() async {
    await storage.database.close();
    storage = await open();
    return StudyController.load(storage, bank);
  }

  final questions = <Question>[];
  Question q(int i) {
    if (questions.isEmpty) {
      questions.addAll(bank.questions.where((q) => q.key.isNotEmpty).take(20));
    }
    return questions[i];
  }

  Future<void> solve(StudyController c, Question q, {DateTime? now}) async {
    await c.start([q]);
    await c.answer(q, q.key.first, 'sure', now: now);
  }

  Future<void> pretendSynced(StudyController c) => c.applySync(
    owner: c.account!,
    sent: c.changedItems(1000),
    received: const [],
    next: const SyncPosition(cursor: 1, generation: 'g', syncedAt: 5),
  );

  test('a version-2 database keeps guest records and gains times without rewriting them', () async {
    await storage.database.close();
    await directory.delete(recursive: true);
    await directory.create();
    final answered = DateTime(2026, 12, 20, 9).millisecondsSinceEpoch;
    final original = initialState()
      ..['bookmarks'] = ['x1']
      ..['attempts'] = [
        {
          'id': 'one',
          'questionId': 'x1',
          'day': '2026-12-20',
          'correct': true,
          'confidence': 'sure',
          'answer': 1,
          'at': answered,
        },
      ]
      ..['progress'] = {
        'x1': {
          'stage': 1,
          'due': '2026-12-23',
          'correct': true,
          'confidence': 'sure',
          'count': 1,
          'lastStudied': '2026-12-20',
        },
        'x2': {'stage': 0, 'due': '2026-12-01', 'correct': false, 'count': 1},
      };
    final old = await databaseFactoryFfi.openDatabase(
      '${directory.path}/study.db',
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE state (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE local_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    final payload = jsonEncode(original);
    await old.insert('state', {'id': 1, 'payload': payload});
    await old.insert('local_metadata', {'key': 'guest_id', 'value': 'guest-1'});
    await old.close();
    storage = await open();
    final c = await StudyController.load(storage, bank);
    expect(c.account, isNull);
    expect(c.guestId, 'guest-1');
    expect(c.bookmarks, ['x1']);
    expect(c.marks['review:x1']!.changedAt, answered);
    expect(c.marks['review:x2']!.changedAt, 1);
    expect(c.marks.containsKey('setting:dailyGoal'), isFalse);
    expect(await storage.read(), payload);
    expect(c.pendingCount, 0, reason: 'a guest never has uploads');
  });

  test(
    'installing an older app and then this one again keeps all records',
    () async {
      var c = await StudyController.load(storage, bank);
      await c.star(q(0).id);
      await c.openAccount(accountA);
      await c.star(q(1).id);
      await storage.database.close();
      final older = await databaseFactoryFfi.openDatabase(
        '${directory.path}/study.db',
        options: OpenDatabaseOptions(version: 2),
      );
      final rows = await older.query('state', where: 'id = 1');
      final guest = parseState(rows.single['payload'] as String);
      expect(guest['bookmarks'], [q(0).id]);
      (guest['bookmarks'] as List).clear();
      guest['edits']['star:${q(0).id}'] = 9000000000000;
      await older.update('state', {
        'payload': jsonEncode(guest),
      }, where: 'id = 1');
      await older.close();
      storage = await open();
      c = await StudyController.load(storage, bank);
      expect(c.account, accountA);
      expect(c.bookmarks, [q(1).id]);
      expect(c.pendingCount, 1);
      expect(await storage.readMarks(), isEmpty);
      await c.closeAccount();
      await c.openAccount(accountB);
    },
  );

  test(
    'every kind of change is marked with its time and survives a restart',
    () async {
      var c = await StudyController.load(storage, bank);
      await c.openAccount(accountA);
      await solve(c, q(0));
      await c.star(q(1).id);
      await c.savePaper(bank.papers.first, true);
      await c.change((s) => s['settings']['dailyGoal'] = 20);
      final expected = {
        'review:${q(0).id}',
        'points:${c.attempts.single['day']}',
        'day:${dayBuckets(c.state).keys.single}',
        'star:${q(1).id}',
        'paper:${bank.papers.first.id}',
        'setting:dailyGoal',
      };
      expect(c.marks.keys.toSet(), expected);
      expect(c.pendingCount, expected.length);
      c = await reload();
      expect(c.account, accountA);
      expect(c.marks.keys.toSet(), expected);
      expect(c.pendingCount, expected.length);
      final sent = {for (final i in c.changedItems(10)) i.item: i.value};
      expect(sent['setting:dailyGoal'], 20);
      expect(jsonEncode(sent), isNot(contains('answer')));
      await pretendSynced(c);
      c = await reload();
      expect(c.pendingCount, 0);
      expect(c.position.cursor, 1);
      expect(c.position.syncedAt, 5);
      await c.star(q(1).id);
      expect(c.changedItems(10).single.value, isNull, reason: 'a deletion');
    },
  );

  test(
    'accounts never see each other and the name is never offered for upload',
    () async {
      final c = await StudyController.load(storage, bank);
      await c.openAccount(accountA);
      await c.change((s) => s['settings']['name'] = '홍길동');
      await c.star(q(0).id);
      await c.closeAccount();
      expect(
        c.account,
        accountA,
        reason: 'records stay visible after sign-out',
      );
      await c.openAccount(accountB);
      expect(c.bookmarks, isEmpty);
      expect(c.changedItems(10), isEmpty);
      await c.star(q(1).id);
      await c.openAccount(accountA);
      expect(c.bookmarks, [q(0).id]);
      expect(
        jsonEncode(c.changedItems(100).map((i) => i.toJson()).toList()),
        isNot(contains('홍길동')),
      );
    },
  );

  test('guest records kept apart return after sign-out', () async {
    final c = await StudyController.load(storage, bank);
    await c.star(q(0).id);
    await c.openAccount(accountA);
    expect(c.bookmarks, isEmpty);
    expect(c.guestHasRecords, isTrue);
    await c.closeAccount();
    expect(c.account, isNull);
    expect(c.bookmarks, [q(0).id]);
  });

  test('joining guest records keeps the later review, both histories and account settings', () async {
    var c = await StudyController.load(storage, bank);
    await solve(c, q(0), now: DateTime(2026, 12, 20, 9));
    await solve(c, q(1), now: DateTime(2026, 12, 20, 9));
    await c.star(q(2).id);
    await c.change((s) {
      s['settings']['dailyGoal'] = 30;
      s['settings']['targetScore'] = 90;
    });
    await c.openAccount(accountA);
    // Both reviews arrive from another phone: one later, one earlier.
    final guestTime = (await storage.readMarks())['review:${q(0).id}']!;
    Map<String, dynamic> review(int count) => {
      's': 3,
      'd': '2027-01-20',
      'c': true,
      'f': 'sure',
      'n': count,
      'l': '2026-12-20',
    };
    await c.applySync(
      owner: accountA,
      sent: const [],
      received: [
        SyncItem('review:${q(0).id}', review(7), guestTime.changedAt + 60000),
        SyncItem('review:${q(1).id}', review(8), 1000),
        SyncItem('setting:dailyGoal', 5, 1000),
        SyncItem('star:${q(3).id}', true, 1000),
      ],
      next: const SyncPosition(cursor: 4, generation: 'g'),
    );
    final before = c.export();
    await c.mergeGuest();
    expect(c.progress[q(0).id]['count'], 7);
    expect(c.progress[q(1).id]['count'], 1);
    expect(c.bookmarks.toSet(), {q(2).id, q(3).id});
    expect(c.state['settings']['dailyGoal'], 5);
    expect(c.state['settings']['targetScore'], 90);
    expect(c.attempts, hasLength(2));
    expect(c.guestHasRecords, isFalse);
    expect(c.changedItems(100).map((i) => i.item).toSet(), {
      'review:${q(1).id}',
      'points:2026-12-20',
      'day:${dayBuckets(c.state).keys.single}',
      'star:${q(2).id}',
      'setting:targetScore',
    });
    c = await reload();
    expect(c.attempts, hasLength(2));
    await c.openAccount(accountB);
    expect(
      c.guestHasRecords,
      isFalse,
      reason: 'not offered to a second account',
    );
    await c.openAccount(accountA);
    // Undo separates them again and takes the joined items off the server.
    // Joined points stay: the server never takes points away.
    await c.undoMerge();
    expect(c.points, 2);
    expect(
      copyRecords(c.state)..remove('mobilePoints'),
      (jsonDecode(before) as Map)..remove('mobilePoints'),
    );
    expect(c.guestHasRecords, isTrue);
    final removed = {for (final i in c.changedItems(100)) i.item: i.value};
    expect(removed.containsKey('star:${q(2).id}'), isTrue);
    expect(removed['star:${q(2).id}'], isNull);
    await c.closeAccount();
    expect(c.bookmarks, [q(2).id]);
    expect(c.attempts, hasLength(2));
  });

  test(
    'an edit made while a request is running is kept and sent next time',
    () async {
      final c = await StudyController.load(storage, bank);
      await c.openAccount(accountA);
      await c.star(q(0).id);
      await c.star(q(1).id);
      final sent = c.changedItems(100);
      await c.star(q(0).id);
      await c.applySync(
        owner: accountA,
        sent: sent,
        received: [
          for (final i in sent) SyncItem(i.item, i.value, i.changedAt),
        ],
        next: const SyncPosition(cursor: 1, generation: 'g'),
      );
      expect(c.bookmarks, [q(1).id]);
      expect(c.changedItems(100).single.item, 'star:${q(0).id}');
    },
  );

  test('the server corrects a time from a phone clock that is ahead', () async {
    final c = await StudyController.load(storage, bank);
    await c.openAccount(accountA);
    await c.star(q(0).id);
    final sent = c.changedItems(10);
    await c.applySync(
      owner: accountA,
      sent: sent,
      received: [SyncItem(sent.single.item, true, 1000)],
      next: const SyncPosition(cursor: 1, generation: 'g'),
    );
    expect(c.marks['star:${q(0).id}']!.changedAt, 1000);
    await c.applySync(
      owner: accountA,
      sent: const [],
      received: [SyncItem('star:${q(0).id}', null, 2000)],
      next: const SyncPosition(cursor: 2, generation: 'g'),
    );
    expect(c.bookmarks, isEmpty);
  });

  test(
    'a reply for another account or an unreadable record changes nothing',
    () async {
      final c = await StudyController.load(storage, bank);
      await c.openAccount(accountA);
      await c.star(q(0).id);
      final before = c.export();
      await expectLater(
        c.applySync(
          owner: accountB,
          sent: const [],
          received: [SyncItem('star:x', true, 1)],
          next: const SyncPosition(cursor: 9),
        ),
        throwsStateError,
      );
      await expectLater(
        c.applySync(
          owner: accountA,
          sent: const [],
          received: [
            const SyncItem('mock:m', {'title': 'broken'}, 1),
          ],
          next: const SyncPosition(cursor: 9),
        ),
        throwsFormatException,
      );
      expect(c.export(), before);
      expect(c.position.cursor, 0);
      expect((await reload()).position.cursor, 0);
    },
  );

  test(
    'answers and sync results wait for each other without losing either',
    () async {
      final c = await StudyController.load(storage, bank);
      await c.openAccount(accountA);
      await Future.wait([
        c.star(q(0).id),
        c.applySync(
          owner: accountA,
          sent: const [],
          received: [SyncItem('star:${q(1).id}', true, 1000)],
          next: const SyncPosition(cursor: 1, generation: 'g'),
        ),
      ]);
      expect(c.bookmarks.toSet(), {q(0).id, q(1).id});
      expect((await reload()).bookmarks.toSet(), {q(0).id, q(1).id});
    },
  );

  test('a mock exam travels as a score line without answers', () async {
    final c = await StudyController.load(storage, bank);
    await c.openAccount(accountA);
    final exam = buildTimedExams(bank).firstWhere((e) => e.available);
    await c.startMock(exam);
    await c.chooseMockAnswer(0);
    await c.finishMock();
    final item = c
        .changedItems(1000)
        .firstWhere((i) => i.item.startsWith('mock:'));
    expect(jsonEncode(item.value), isNot(contains('answers')));
    await c.openAccount(accountB);
    await c.applySync(
      owner: accountB,
      sent: const [],
      received: [
        SyncItem(item.item, jsonDecode(jsonEncode(item.value)), item.changedAt),
      ],
      next: const SyncPosition(cursor: 1, generation: 'g'),
    );
    expect(c.mockHistory, isEmpty);
    expect(c.state['mobileMockSummaries'], hasLength(1));
    expect((await reload()).state['mobileMockSummaries'], hasLength(1));
  });

  test(
    'removing a deleted account keeps or erases its records on this phone',
    () async {
      var c = await StudyController.load(storage, bank);
      await c.star(q(0).id);
      await c.openAccount(accountA);
      await c.mergeGuest();
      await c.star(q(1).id);
      await c.removeAccount(keepRecords: true);
      expect(c.account, isNull);
      expect(c.bookmarks.toSet(), {q(0).id, q(1).id});
      expect(await storage.read(account: accountA), isNull);
      await c.openAccount(accountA);
      await c.mergeGuest();
      await c.removeAccount(keepRecords: false);
      expect(c.bookmarks, isEmpty);
      expect(await storage.readGuestCopy(), isNull);
      c = await reload();
      expect(c.account, isNull);
      expect(c.bookmarks, isEmpty);
      expect(await storage.database.query('sync_marks'), isEmpty);
    },
  );

  test(
    'a record the server would refuse stays local and does not block the rest',
    () async {
      final c = await StudyController.load(storage, bank);
      await c.openAccount(accountA);
      await c.change((s) {
        s['progress']['bad date'] = {
          'stage': 0,
          'due': '2026-13-40',
          'correct': true,
          'count': 1,
        };
        s['progress']['x9'] = {
          'stage': 0,
          'due': '2026-13-40',
          'correct': true,
          'count': 1,
        };
        s['progress']['fine'] = {
          'stage': 0,
          'due': '2026-12-30',
          'correct': true,
          'count': 1,
        };
      });
      expect(c.changedItems(10).map((i) => i.item), ['review:fine']);
      expect(c.progress, hasLength(3));
    },
  );
}
