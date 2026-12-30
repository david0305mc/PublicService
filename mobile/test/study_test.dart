import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'unsplit_bank.dart';

class MemoryStorage implements StudyStorage {
  String? value;
  bool fail = false;
  int? lastBackupAt;
  String? guestId;
  // Existing flow tests represent a returning guest. Login tests use false.
  bool guestEntryAccepted = true;
  bool googleEntryPreferred = false;
  @override
  Future<bool> readGoogleEntryPreferred() async => googleEntryPreferred;
  @override
  Future<bool> readGuestEntryAccepted() async => guestEntryAccepted;
  @override
  Future<void> writeGuestEntryAccepted({
    bool accepted = true,
    bool googlePreferred = false,
  }) async {
    if (fail) throw StateError('Disk full');
    guestEntryAccepted = accepted;
    googleEntryPreferred = googlePreferred;
  }

  final accounts = <String, String>{};
  final savedMarks = <String, Map<String, SyncMark>>{};
  final positions = <String, SyncPosition>{};
  String? active;
  String? guestCopy;
  @override
  Future<String?> read({String? account}) async =>
      account == null ? value : accounts[account];
  @override
  Future<String?> readActiveAccount() async => active;
  @override
  Future<String?> readGuestCopy() async => guestCopy;
  @override
  Future<Map<String, SyncMark>> readMarks({String? account}) async => {
    ...?savedMarks[account ?? ''],
  };
  @override
  Future<SyncPosition> readPosition(String account) async =>
      positions[account] ?? const SyncPosition();
  @override
  Future<void> commit(StudyCommit c) async {
    if (fail) throw StateError('Disk full');
    if (c.removeGuest) {
      value = null;
      savedMarks.remove('');
    }
    if (c.removeAccount != null) {
      accounts.remove(c.removeAccount);
      savedMarks.remove(c.removeAccount);
      positions.remove(c.removeAccount);
    }
    if (c.removeGuestCopy) guestCopy = null;
    guestCopy = c.guestCopy ?? guestCopy;
    if (c.payload != null) {
      c.account == null
          ? value = c.payload
          : accounts[c.account!] = c.payload!;
    }
    if (c.account != null && c.position != null) {
      positions[c.account!] = c.position!;
    }
    (savedMarks[c.account ?? ''] ??= {}).addAll(c.marks);
    if (c.activate) active = c.account;
  }

  @override
  Future<String?> readGuestId() async => guestId;
  @override
  Future<int?> readLastBackupAt() async => lastBackupAt;
  @override
  Future<void> writeLastBackupAt(int value) async {
    if (fail) throw StateError('Disk full');
    lastBackupAt = value;
  }

  @override
  Future<void> writeGuestId(String value) async {
    if (fail) throw StateError('Disk full');
    guestId = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('bundled questions retain full source, options and scoring keys', () {
    expect(bank.questions.length, greaterThan(3800));
    expect(
      bank.questions.map((q) => q.id).toSet().length,
      bank.questions.length,
    );
    for (final q in bank.questions) {
      expect(q.body, isNotEmpty, reason: q.id);
      expect(q.options.length, q.authored['options'].length, reason: q.id);
      expect(
        q.key.every((k) => k >= 0 && k < q.options.length),
        isTrue,
        reason: q.id,
      );
      if (q.official) {
        expect(q.data['sourceUrl'], startsWith('https:'), reason: q.id);
        expect(q.data['answerSourceUrl'], startsWith('https:'), reason: q.id);
        expect(q.year, greaterThan(2000));
      }
    }
    final civil = bank.questions.firstWhere(
      (q) => q.id == 'official-2024-national-mechanics-01',
    );
    expect(civil.body, contains('<img'));
    expect(civil.data['optionsHtml'].join(), contains('<math'));
    expect(
      bank.questions
          .firstWhere((q) => q.subject == 'korean' && q.official)
          .body,
      contains('①'),
    );
  });
  test(
    'offline answers, stars and checkpoint survive restart; no double grading',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      final q = bank.questions.first;
      await c.start([q, bank.questions[1]]);
      await c.answer(q, q.key.first, 'sure', now: DateTime(2026, 12, 25));
      await c.star(q.id);
      final resumed = await StudyController.load(storage, bank);
      expect(resumed.canResume, isTrue);
      expect(resumed.session!['answers'][q.id]['correct'], isTrue);
      expect(resumed.progress[q.id]['due'], '2026-12-26');
      expect(resumed.bookmarks, contains(q.id));
      await expectLater(resumed.answer(q, 0, 'sure'), throwsStateError);
      expect(resumed.attempts, hasLength(1));
      await resumed.next();
      expect(resumed.session!['index'], 1);
    },
  );
  test(
    'multiple official answers accepted; void questions never graded',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final multi = bank.questions.firstWhere((q) => q.key.length > 1);
      await c.start([multi]);
      await c.answer(multi, multi.key.last, 'unsure');
      expect(c.attempts.last['correct'], isTrue);
      final excluded = bank.questions.firstWhere((q) => q.key.isEmpty);
      await c.start([excluded]);
      await expectLater(c.answer(excluded, 0, 'sure'), throwsStateError);
      expect(c.attempts, hasLength(1));
    },
  );
  test('failed disk write leaves state and checkpoint unchanged', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final q = bank.questions.first;
    await c.start([q]);
    final before = c.export();
    storage.fail = true;
    await expectLater(c.answer(q, q.key.first, 'sure'), throwsStateError);
    expect(c.export(), before);
    expect(c.busy, isFalse);
  });
  test(
    'web backup round trip preserves unknown fields and web checkpoints',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final web = initialState();
      web['session'] = {'web': 'checkpoint'};
      web['mock'] = {'web': 'mock'};
      web['futureField'] = {'keep': true};
      await c.restore(jsonEncode(web));
      await c.star(bank.questions.first.id);
      final result = parseState(c.export());
      expect(result['session'], web['session']);
      expect(result['mock'], web['mock']);
      expect(result['futureField'], web['futureField']);
      expect(result['bookmarks'], hasLength(1));
    },
  );
  test('malformed backup cannot replace existing records', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.star(bank.questions.first.id);
    final before = c.export();
    final invalid = initialState();
    invalid['progress'] = {
      'bad': {'stage': 9, 'due': 'invalid'},
    };
    await expectLater(c.restore(jsonEncode(invalid)), throwsFormatException);
    expect(c.export(), before);
  });
  test(
    'changed grading revision blocks continuation without deleting history',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final q = bank.questions.first;
      await c.start([q]);
      await c.answer(q, q.key.first, 'sure');
      await c.change(
        (s) => s['mobileSession']['revisions'][q.id] = q.revision - 1,
      );
      expect(c.canResume, isFalse);
      expect(c.attempts, hasLength(1));
    },
  );
  test('SQLite commits persist for a fresh controller', () async {
    sqfliteFfiInit();
    final storage = await SqliteStudyStorage.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final db = storage.database;
    final c = await StudyController.load(storage, bank);
    await c.start([bank.questions.first]);
    await c.answer(
      bank.questions.first,
      bank.questions.first.key.first,
      'sure',
    );
    final loaded = await StudyController.load(storage, bank);
    expect(loaded.attempts, hasLength(1));
    expect(loaded.session!['answers'], isNotEmpty);
    await db.close();
  });
  test('version-1 SQLite upgrades in place and keeps a stable guest outside backups', () async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp(
      'gongbu-guest-test-',
    );
    final path = '${directory.path}/study.db';
    final original = initialState()..['bookmarks'] = [bank.questions.first.id];
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE state (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)',
          );
        },
      ),
    );
    await old.insert('state', {'id': 1, 'payload': jsonEncode(original)});
    await old.close();
    final storage = await SqliteStudyStorage.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    final c = await StudyController.load(storage, bank);
    expect(c.bookmarks, original['bookmarks']);
    expect(c.guestId, startsWith('guest-'));
    expect(c.export(), isNot(contains(c.guestId)));
    final identity = c.guestId;
    await c.restore(jsonEncode(initialState()));
    await storage.database.close();
    final reopened = await SqliteStudyStorage.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    final restored = await StudyController.load(reopened, bank);
    expect(restored.guestId, identity);
    await reopened.database.close();
    await directory.delete(recursive: true);
  });
}
