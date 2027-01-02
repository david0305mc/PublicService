import 'dart:convert';
import 'dart:io' show FileSystemException;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html;
import 'package:sqflite/sqflite.dart';

import 'hann_papers.dart';
import 'study_state.dart';
import 'study_merge.dart';
import 'sync_items.dart';
export 'study_state.dart';
export 'study_merge.dart';
export 'sync_items.dart';
part 'study_account.dart';
part 'study_library.dart';
part 'study_points.dart';
part 'study_mock.dart';
part 'study_hann.dart';
part 'study_quick.dart';
part 'question_status.dart';

String dayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class Question {
  Question(
    this.data, {
    this.hannPaper,
    this.hannLayout,
    this.hannReferences = const [],
    this.topic,
    this.autoCredit = false,
  });

  // History records with region layouts use their own catalog.
  factory Question.hann(Map<String, dynamic> record) => Question(
    record,
    hannPaper: record.remove('hannPaper') as HannPaper,
    hannLayout: record.remove('layout') as HannLayout,
    topic: record.remove('topic') as String,
    hannReferences:
        (record.remove('hannReferences') as List?)
            ?.cast<Map<String, dynamic>>() ??
        const [],
    autoCredit: record.remove('autoCredit') == true,
  );
  final HannPaper? hannPaper;
  final HannLayout? hannLayout;
  final List<Map<String, dynamic>> hannReferences;
  final String? topic;
  final bool autoCredit;
  bool _flag(String code) =>
      (data['statusFlags'] as List?)?.contains(code) == true;
  bool get mockEligible => canPractice && !_flag('all');
  bool get officialError => _flag('error');
  bool get canPractice => !autoCredit && !officialError && key.isNotEmpty;
  bool get lawChanged => _flag('law') || _flag('standard');
  bool get pendingExplanation => _flag('pending');
  List<QuestionStatus> get statuses => [
    if (officialError) QuestionStatus.error,
    if (_flag('all'))
      QuestionStatus.allAccepted
    else if (autoCredit)
      QuestionStatus.credit
    else if (key.isEmpty)
      QuestionStatus.unscored
    else if (key.length > 1)
      QuestionStatus.multiple,
    if (_flag('law')) QuestionStatus.law,
    if (_flag('standard')) QuestionStatus.standard,
    if (_flag('changed')) QuestionStatus.changed,
    if (pendingExplanation) QuestionStatus.pending,
  ];
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get subject => data['subjectId'] as String;
  // Long text comes from the question's pack and can be dropped again. Reading
  // it too early is a missing load, so fail instead of showing an empty page.
  static const _textFields = [
    'bodyHtml',
    'optionsHtml',
    'solutionHtml',
    'explanation',
    'circuit',
    'choiceNotes',
    'review',
    'prompt',
    'text',
  ];
  bool get hasText => data.containsKey('bodyHtml');
  dynamic _text(String field) =>
      hasText ? data[field] : throw StateError('문항 본문을 아직 읽지 않았습니다: $id');
  void _dropText() {
    _textFields.forEach(data.remove);
    _view = null;
  }

  String get prompt => _text('prompt') as String;
  String get body => _text('bodyHtml') as String;
  String get explanation => _text('explanation') as String? ?? '해설 준비 중';
  String get solutionHtml => _text('solutionHtml') as String? ?? '';
  List<dynamic> get choiceNotes => _text('choiceNotes') as List? ?? const [];
  Object? get review => _text('review');
  // Always available, for lists. The generator cuts it at 80 characters.
  String get preview {
    final text = data['preview'] as String? ?? prompt;
    return text.runes.length < 80 ? text : '$text…';
  }

  bool matchesIndex(String query) =>
      '$preview ${data['unit']}'.toLowerCase().contains(query);
  // Keep the original transcript intact. Only split the standalone answer
  // list. The indexed options can be abbreviated or lack passage underlines.
  ({String stem, List<String> choices})? _view;
  ({String stem, List<String> choices}) get presentation =>
      _view ??= _presentation();
  ({String stem, List<String> choices}) _presentation() {
    if (data['answerLabelsOnly'] != true) return (stem: body, choices: options);
    const marker = '<ol class="paper-choices">';
    final split = body.lastIndexOf(marker);
    if (split < 0) {
      // Full-page images and inline grammar questions already carry the labels.
      return (stem: body, choices: const <String>[]);
    }
    final stem = '${body.substring(0, split)}</div>';
    if (structured) return (stem: stem, choices: options);
    final list = html.parseFragment(body).querySelector('ol.paper-choices')!;
    final choices = [
      for (final li in list.children) li.children.last.innerHtml,
    ];
    if (choices.length != options.length || choices.any((v) => v.isEmpty)) {
      return (stem: body, choices: const <String>[]);
    }
    return (stem: stem, choices: choices);
  }

  int get year => (data['year'] as int?) ?? 0;
  int get revision => (data['gradingRevision'] as int?) ?? 1;
  List<String> get options => (_text('optionsHtml') as List).cast<String>();
  List<int> get key =>
      (officialError && !autoCredit) ||
          data['voided'] == true ||
          data['answer'] == null
      ? []
      : ((data['acceptedAnswers'] as List?)?.cast<int>() ??
            [data['answer'] as int]);
  bool get official => data['kind'] == 'official';
  bool get technicalPractice =>
      data['kind'] == 'sample' && isTechnicalProgram(data['programId']);
  bool get forecast => technicalPractice && id.startsWith('forecast-');
  bool get hasPaper => official || technicalPractice;
  // The transcript has its own table, formula and image blocks.
  bool get structured => data['structured'] == true;
  // Library badges use any pending review; timed mocks only the subject's own.
  bool get reviewPending => data['partialReview'] != null;
  bool get subjectReviewPending => data['partialReview'] == 'subject';
  String get packPath => hannPaper != null
      ? 'device/${data['examId']}'
      : 'packs/${data['examType'] ?? 'sample'}/$subject.json';
  String get practicePeriod =>
      forecast && year < 2024 ? '연습 세트 $year' : '$year년 기준';
  String get label => technicalPractice
      ? "$practicePeriod ${data['examName']} · ${data['unit']} ${data['number']}번"
      : official
      ? '${data['examName']} · $year년 · ${data['number']}번'
      : '스마트 기출 자체 예제';
}

/// A question pack could not be read. No study record has been changed.
class QuestionTextException implements Exception {
  const QuestionTextException(this.path);
  final String path;
  @override
  String toString() => '문항 본문을 읽지 못했습니다: $path';
}

class QuestionBank {
  QuestionBank(
    this.version,
    this.subjects,
    this.questions, {
    this.tracks = const [],
    this.examRules = const {},
    this._assets,
    this._maxPacks,
  });
  final String version;
  final List<Map<String, dynamic>> subjects;
  final List<Question> questions;
  final List<Map<String, dynamic>> tracks;
  final Map<String, dynamic> examRules;
  final AssetBundle? _assets;
  final int? _maxPacks;
  late final List<StudyPaper> papers = buildStudyPapers(this);
  late final timedExams = buildTimedExams(this);
  late final paperById = {for (final paper in papers) paper.id: paper};
  late final paperForQuestion = {
    for (final paper in papers)
      for (final q in paper.questions) q.id: paper,
  };
  late final byId = {for (final q in questions) q.id: q};
  String subjectName(String id) =>
      subjects.firstWhere((s) => s['id'] == id)['name'] as String;

  // The index lists every question with its key and preview. Question text lives
  // in one pack per exam and subject, read on demand (mobile/BANK_SPLIT_DESIGN.md).
  static Future<QuestionBank> load({
    AssetBundle? bundle,
    int? maxPacks = 8,
  }) async {
    final assets = bundle ?? rootBundle;
    final index = await _readBankFile(assets, 'index.json');
    if (index['schemaVersion'] != _schema) {
      throw const FormatException('지원하지 않는 문제 자료입니다.');
    }
    return QuestionBank(
      index['contentVersion'] as String,
      (index['subjects'] as List).cast<Map<String, dynamic>>(),
      _indexQuestions(index),
      tracks: ((index['tracks'] as List?) ?? []).cast<Map<String, dynamic>>(),
      examRules: (index['examRules'] as Map?)?.cast<String, dynamic>() ?? {},
      assets: assets,
      maxPacks: maxPacks,
    );
  }

  /// Reads every pack and keeps it. For content tests, not for the app.
  static Future<QuestionBank> loadAll({AssetBundle? bundle}) async {
    final bank = await load(bundle: bundle, maxPacks: null);
    await bank.ensureLoaded(bank.questions);
    return bank;
  }

  static const _schema = 2;
  late final Map<String, List<Question>> _byPack = () {
    final packs = <String, List<Question>>{};
    for (final q in questions) {
      (packs[q.packPath] ??= []).add(q);
    }
    return packs;
  }();
  // Least recently used first.
  final _loaded = <String>{};
  final _loading = <String, Future<void>>{};
  final _pins = <String, int>{};

  /// Keeps the text of [questions] in memory until [release]. Load it with
  /// [ensureLoaded]; holding alone does not read anything.
  void hold(Iterable<Question> questions) {
    for (final path in {for (final q in questions) q.packPath}) {
      _pins[path] = (_pins[path] ?? 0) + 1;
    }
  }

  void release(Iterable<Question> questions) {
    for (final path in {for (final q in questions) q.packPath}) {
      final left = (_pins[path] ?? 0) - 1;
      left > 0 ? _pins[path] = left : _pins.remove(path);
    }
    _trim();
  }

  /// Reads the packs [questions] still need. Throws [QuestionTextException].
  Future<void> ensureLoaded(Iterable<Question> questions) async {
    final wanted = questions.toList();
    final missing = <String>{};
    for (final path in {for (final q in wanted) q.packPath}) {
      if (_loaded.remove(path)) _loaded.add(path);
    }
    for (final q in wanted) {
      if (!q.hasText) missing.add(q.packPath);
    }
    if (missing.isEmpty) return;
    hold(wanted);
    try {
      await Future.wait([
        for (final path in missing)
          _loading[path] ??= _loadPack(path).whenComplete(() {
            // Do not return the removed future; it would wait for itself.
            _loading.remove(path);
          }),
      ]);
    } finally {
      release(wanted);
    }
  }

  Future<void> _loadPack(String path) async {
    final bodies = await _readPack(path);
    for (final q in _byPack[path]!) {
      q.data.addAll(bodies[q.id]!);
    }
    _loaded.add(path);
    _trim();
  }

  Future<Map<String, Map<String, dynamic>>> _readPack(String path) async {
    try {
      final pack = await _readBankFile(_assets!, path);
      final bodies = (pack['questions'] as Map)
          .cast<String, Map<String, dynamic>>();
      final expected = _byPack[path]!;
      if (pack['schemaVersion'] != _schema ||
          pack['contentVersion'] != version ||
          bodies.length != expected.length ||
          expected.any((q) => bodies[q.id]?['bodyHtml'] is! String)) {
        throw const FormatException('목록과 본문 자료가 다릅니다.');
      }
      return bodies;
    } catch (_) {
      throw QuestionTextException(path);
    }
  }

  void _trim() {
    final limit = _maxPacks;
    if (limit == null) return;
    for (final path in _loaded.toList()) {
      if (_loaded.length <= limit) return;
      if (_pins.containsKey(path)) continue;
      _loaded.remove(path);
      for (final q in _byPack[path]!) {
        q._dropText();
      }
    }
  }

  /// IDs of [questions] whose full text contains [query] (lower case). Packs are
  /// read one at a time and not kept. Returns null once [cancelled] is true.
  Future<Set<String>?> searchText(
    String query,
    Iterable<Question> questions, {
    required bool Function() cancelled,
  }) async {
    final scope = <String, List<Question>>{};
    for (final q in questions) {
      (scope[q.packPath] ??= []).add(q);
    }
    final found = <String>{};
    for (final entry in scope.entries) {
      if (cancelled()) return null;
      final bodies = entry.value.every((q) => q.hasText)
          ? {for (final q in entry.value) q.id: q.data}
          : await _readPack(entry.key);
      for (final q in entry.value) {
        final body = bodies[q.id]!;
        final text = (body['text'] ?? body['prompt']) as String;
        if (text.toLowerCase().contains(query)) found.add(q.id);
      }
    }
    return cancelled() ? null : found;
  }

  static Future<Map<String, dynamic>> _readBankFile(
    AssetBundle assets,
    String path,
  ) async {
    final bytes = await assets.load('assets/bank/$path');
    return jsonDecode(utf8.decode(Uint8List.sublistView(bytes)))
        as Map<String, dynamic>;
  }

  // Paper details are stored once. `order` holds runs of [paper, count], which
  // restore the original order even when two papers interleave.
  static List<Question> _indexQuestions(Map<String, dynamic> index) {
    final papers = (index['papers'] as List).cast<Map<String, dynamic>>();
    final used = List.filled(papers.length, 0);
    final questions = <Question>[];
    final ids = <String>{};
    for (final run in (index['order'] as List).cast<List>()) {
      final position = run[0] as int;
      final shared = {...papers[position]};
      final rows = shared.remove('questions') as List;
      final end = used[position] + (run[1] as int);
      for (final row in rows.sublist(used[position], end)) {
        final question = Question({
          'gradingRevision': 1,
          'contentRevision': 1,
          'answerLabelsOnly': false,
          ...shared,
          ...row as Map<String, dynamic>,
        });
        if (!ids.add(question.id)) {
          throw FormatException('문항이 중복되었습니다: ${question.id}');
        }
        questions.add(question);
      }
      used[position] = end;
    }
    for (var i = 0; i < papers.length; i++) {
      if (used[i] != (papers[i]['questions'] as List).length) {
        throw const FormatException('문제 목록의 순서 정보가 다릅니다.');
      }
    }
    return questions;
  }
}

/// Where an account's records stand compared with the server.
class SyncPosition {
  const SyncPosition({this.cursor = 0, this.generation, this.syncedAt});
  final int cursor;
  final String? generation;
  final int? syncedAt;
}

/// One all-or-nothing write. A null [account] means the guest records.
class StudyCommit {
  const StudyCommit({
    this.account,
    this.payload,
    this.marks = const {},
    this.position,
    this.activate = false,
    this.removeGuest = false,
    this.guestCopy,
    this.removeGuestCopy = false,
    this.removeAccount,
  });
  final String? account;
  final String? payload;
  final Map<String, SyncMark> marks;
  final SyncPosition? position;

  /// Opens [account] on the next start.
  final bool activate;
  final bool removeGuest;

  /// Guest records kept aside so that joining them can be undone.
  final String? guestCopy;
  final bool removeGuestCopy;
  final String? removeAccount;
}

abstract class StudyStorage {
  Future<int> readReaderSize();
  Future<void> writeReaderSize(int size);
  Future<String?> read({String? account});
  Future<void> commit(StudyCommit commit);
  Future<Map<String, SyncMark>> readMarks({String? account});
  Future<SyncPosition> readPosition(String account);
  Future<String?> readActiveAccount();
  Future<String?> readGuestCopy();
  Future<String?> readGuestId();
  Future<void> writeGuestId(String value);
  Future<bool> readGuestEntryAccepted();
  Future<bool> readGoogleEntryPreferred();
  Future<void> writeGuestEntryAccepted({
    bool accepted = true,
    bool googlePreferred = false,
  });
}

class SqliteStudyStorage implements StudyStorage {
  SqliteStudyStorage(this.database);
  final Database database;
  @override
  Future<int> readReaderSize() async {
    final rows = await database.query(
      'local_metadata',
      where: 'key = ?',
      whereArgs: ['reader_size'],
    );
    return rows.isEmpty
        ? 17
        : int.tryParse(rows.first['value'] as String) ?? 17;
  }

  @override
  Future<void> writeReaderSize(int size) async {
    await database.insert('local_metadata', {
      'key': 'reader_size',
      'value': '$size',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<SqliteStudyStorage> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath = path ?? '${await getDatabasesPath()}/gongbu.db';
    final db = await selectedFactory.openDatabase(
      selectedPath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE state (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE local_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await _createAccountTables(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              'CREATE TABLE local_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
            );
          }
          if (oldVersion < 3) {
            await _createAccountTables(db);
            // An older app that was installed in between changed guest records
            // without marking them. Their times are derived again.
            await db.delete('sync_marks', where: "account = ''");
          }
        },
      ),
    );
    return SqliteStudyStorage(db);
  }

  // Row 1 of `state` stays the guest's, where every earlier version kept it.
  // Row 2 is the guest copy from before records were joined to an account.
  static const _guestRow = 1;
  static const _guestCopyRow = 2;

  // An older app sets the version back but leaves these tables, so they can
  // already exist when this version returns.
  static Future<void> _createAccountTables(DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS account_state (account TEXT PRIMARY KEY, payload TEXT NOT NULL, '
      'cursor INTEGER NOT NULL DEFAULT 0, generation TEXT, synced_at INTEGER)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS sync_marks (account TEXT NOT NULL, item TEXT NOT NULL, '
      'changed_at INTEGER NOT NULL, dirty INTEGER NOT NULL, '
      'PRIMARY KEY (account, item)) WITHOUT ROWID',
    );
  }

  Future<String?> _guestPayload(int row) async {
    final rows = await database.query(
      'state',
      where: 'id = ?',
      whereArgs: [row],
    );
    return rows.isEmpty ? null : rows.first['payload'] as String;
  }

  Future<Map<String, Object?>?> _accountRow(
    String account,
    List<String> columns,
  ) async => (await database.query(
    'account_state',
    columns: columns,
    where: 'account = ?',
    whereArgs: [account],
  )).firstOrNull;

  @override
  Future<String?> read({String? account}) async => account == null
      ? _guestPayload(_guestRow)
      : (await _accountRow(account, ['payload']))?['payload'] as String?;

  @override
  Future<String?> readGuestCopy() => _guestPayload(_guestCopyRow);

  @override
  Future<Map<String, SyncMark>> readMarks({String? account}) async => {
    for (final row in await database.query(
      'sync_marks',
      where: 'account = ?',
      whereArgs: [account ?? ''],
    ))
      row['item'] as String: SyncMark(
        row['changed_at'] as int,
        dirty: row['dirty'] == 1,
      ),
  };

  @override
  Future<SyncPosition> readPosition(String account) async {
    final row = await _accountRow(account, [
      'cursor',
      'generation',
      'synced_at',
    ]);
    return SyncPosition(
      cursor: row?['cursor'] as int? ?? 0,
      generation: row?['generation'] as String?,
      syncedAt: row?['synced_at'] as int?,
    );
  }

  @override
  Future<String?> readActiveAccount() async =>
      (await database.query(
            'local_metadata',
            where: 'key = ?',
            whereArgs: ['active_account'],
          )).firstOrNull?['value']
          as String?;

  @override
  Future<void> commit(StudyCommit c) => database.transaction((txn) async {
    final batch = txn.batch();
    void remove(String account) {
      batch.delete('sync_marks', where: 'account = ?', whereArgs: [account]);
      account.isEmpty
          ? batch.delete('state', where: 'id = ?', whereArgs: [_guestRow])
          : batch.delete(
              'account_state',
              where: 'account = ?',
              whereArgs: [account],
            );
    }

    if (c.removeGuest) remove('');
    if (c.removeAccount != null) remove(c.removeAccount!);
    if (c.removeGuestCopy) {
      batch.delete('state', where: 'id = ?', whereArgs: [_guestCopyRow]);
    }
    if (c.guestCopy != null) {
      batch.insert('state', {
        'id': _guestCopyRow,
        'payload': c.guestCopy,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    final account = c.account;
    if (c.payload != null) {
      account == null
          ? batch.insert('state', {
              'id': _guestRow,
              'payload': c.payload,
            }, conflictAlgorithm: ConflictAlgorithm.replace)
          : batch.rawInsert(
              'INSERT INTO account_state(account, payload) VALUES (?, ?) '
              'ON CONFLICT(account) DO UPDATE SET payload = excluded.payload',
              [account, c.payload],
            );
    }
    if (account != null && c.position != null) {
      batch.update(
        'account_state',
        {
          'cursor': c.position!.cursor,
          'generation': c.position!.generation,
          'synced_at': c.position!.syncedAt,
        },
        where: 'account = ?',
        whereArgs: [account],
      );
    }
    for (final e in c.marks.entries) {
      batch.insert('sync_marks', {
        'account': account ?? '',
        'item': e.key,
        'changed_at': e.value.changedAt,
        'dirty': e.value.dirty ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (c.activate) {
      account == null
          ? batch.delete(
              'local_metadata',
              where: 'key = ?',
              whereArgs: ['active_account'],
            )
          : batch.insert('local_metadata', {
              'key': 'active_account',
              'value': account,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  });

  @override
  Future<String?> readGuestId() async {
    final rows = await database.query(
      'local_metadata',
      where: 'key = ?',
      whereArgs: ['guest_id'],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  @override
  Future<void> writeGuestId(String value) => database.transaction((txn) async {
    await txn.insert('local_metadata', {
      'key': 'guest_id',
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.abort);
  });

  @override
  Future<bool> readGuestEntryAccepted() async {
    final rows = await database.query(
      'local_metadata',
      where: 'key = ?',
      whereArgs: ['guest_entry_accepted'],
    );
    return rows.isNotEmpty && rows.first['value'] == 'true';
  }

  @override
  Future<bool> readGoogleEntryPreferred() async {
    final rows = await database.query(
      'local_metadata',
      where: 'key = ?',
      whereArgs: ['preferred_login_provider'],
    );
    return rows.isNotEmpty && rows.first['value'] == 'google';
  }

  @override
  Future<void> writeGuestEntryAccepted({
    bool accepted = true,
    bool googlePreferred = false,
  }) async {
    await database.transaction((txn) async {
      await txn.insert('local_metadata', {
        'key': 'guest_entry_accepted',
        'value': '$accepted',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert('local_metadata', {
        'key': 'preferred_login_provider',
        'value': googlePreferred
            ? 'google'
            : accepted
            ? 'guest'
            : 'none',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }
}

class StudyController extends ChangeNotifier {
  StudyController(this.storage, this._bank, this.state, this.guestId);
  final StudyStorage storage;
  QuestionBank _bank;
  QuestionBank get bank => _bank;

  Future<void> addHannPaper(
    HannPaper paper,
    HannFiles files, {
    required bool pick,
    required void Function(double) progress,
  }) async {
    if (busy || bank.hasHannPaper(paper)) return;
    busy = true;
    notifyListeners();
    try {
      final records = await paper.records();
      if (!await files.install(paper, pick: pick, progress: progress)) return;
      _bank = _bank._withHann(records.map(Question.hann).toList());
    } finally {
      busy = false;
      notifyListeners();
    }
    await finishExpiredMock();
  }

  Future<({List<HannPaper> added, int skipped})?> importHannPdfs(
    List<HannPaper> papers,
    HannFiles files, {
    required void Function(int, int) checked,
  }) async {
    if (busy) return null;
    busy = true;
    notifyListeners();
    try {
      final result = await files.importPdfs([
        for (final p in papers)
          if (!p.imagesOnly && !bank.hasHannPaper(p)) p,
      ], checked);
      if (result == null || result.added.isEmpty) return result;
      final questions = <Question>[];
      for (final p in result.added) {
        questions.addAll((await p.records()).map(Question.hann));
      }
      _bank = _bank._withHann(questions);
      return result;
    } finally {
      busy = false;
      notifyListeners();
      await finishExpiredMock();
    }
  }

  Future<void> removeHannPaper(HannPaper paper, HannFiles files) async {
    if (bank.hasBundledHistory && bank.hasHannPaper(paper)) {
      throw const HannFileError('앱에 내장된 문제지는 삭제할 수 없어요.');
    }
    if (busy || usingHannPaper(paper)) {
      throw const HannFileError('진행 중인 풀이를 마치고 삭제해 주세요.');
    }
    busy = true;
    notifyListeners();
    try {
      final file = files.file(paper);
      if (await file.exists()) await file.delete();
      _bank = _bank._withHann([], remove: paper.examId);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Map<String, dynamic> state;
  // Device identity is held separately from portable learning data. Importing
  // another backup must never import its guest or future account credentials.
  final String guestId;
  bool busy = false;
  // Whose records are open; null for the guest. See study_account.dart.
  String? account;
  Map<String, SyncMark> marks = {};
  SyncPosition position = const SyncPosition();
  // Guest records that are waiting beside an open account.
  bool guestHasRecords = false;
  Future<void> _tail = Future.value();
  final _statusOptions = <StatusOption, bool>{};
  int readerSize = 17;
  Future<void> setReaderSize(int value) async {
    await storage.writeReaderSize(value);
    readerSize = value;
    notifyListeners();
  }

  bool guestEntryAccepted = false;
  bool googleEntryPreferred = false;
  void notifyDeviceMetadata() => notifyListeners();
  List<dynamic> get attempts => state['attempts'] as List;
  Map<String, dynamic> get progress =>
      state['progress'] as Map<String, dynamic>;
  List<dynamic> get bookmarks => state['bookmarks'] as List;
  Map<String, dynamic>? get session =>
      state['mobileSession'] as Map<String, dynamic>?;
  List<Question> get sessionQuestions => session == null
      ? []
      : (session!['ids'] as List).map((id) => bank.byId[id]!).toList();
  bool get canResume =>
      session != null &&
      (session!['ids'] as List).every(
        (id) =>
            bank.byId.containsKey(id) &&
            session!['revisions'][id] == bank.byId[id]!.revision,
      );
  static Future<StudyController> load(
    StudyStorage storage,
    QuestionBank bank,
  ) async {
    var account = await storage.readActiveAccount();
    var saved = await storage.read(account: account);
    if (account != null && saved == null) {
      account = null;
      saved = await storage.read();
    }
    final parsed = saved == null ? initialState() : parseState(saved);
    var guestId = await storage.readGuestId();
    if (guestId == null) {
      guestId =
          'guest-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
      await storage.writeGuestId(guestId);
    }
    final controller = StudyController(storage, bank, parsed, guestId);
    await controller._readAccountDetails(account);
    controller.guestEntryAccepted = await storage.readGuestEntryAccepted();
    controller.googleEntryPreferred = await storage.readGoogleEntryPreferred();
    await controller._loadStatusOptions();
    controller.readerSize = (await storage.readReaderSize()).clamp(15, 23);
    await controller.finishExpiredMock();
    return controller;
  }

  Future<void> continueAsGuest() async {
    if (busy) throw StateError('기록을 저장하고 있습니다.');
    busy = true;
    notifyListeners();
    try {
      await storage.writeGuestEntryAccepted();
      guestEntryAccepted = true;
      googleEntryPreferred = false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  // This is a local entry preference, never proof of a Google/app account.
  Future<void> preferGoogleEntry({bool restoreNextLaunch = true}) async {
    if (busy) throw StateError('기록을 저장하고 있습니다.');
    await storage.writeGuestEntryAccepted(
      accepted: false,
      googlePreferred: restoreNextLaunch,
    );
    guestEntryAccepted = false;
    googleEntryPreferred = restoreNextLaunch;
    notifyListeners();
  }

  // Text needed by the change is read first. If that fails, nothing is saved.
  Future<void> change(
    void Function(Map<String, dynamic>) update, {
    Iterable<Question> needs = const [],
  }) async {
    if (busy) throw StateError('기록을 저장하고 있습니다.');
    busy = true;
    notifyListeners();
    try {
      await bank.ensureLoaded(needs);
      await _exclusive(() async {
        final next = copyRecords(state);
        update(next);
        if (account != null) keepPoints(state, next);
        final changed = changedMarks(
          state,
          next,
          marks,
          DateTime.now().millisecondsSinceEpoch,
        );
        // Publish the UI state only after SQLite has committed successfully.
        await storage.commit(
          StudyCommit(
            account: account,
            payload: jsonEncode(next),
            marks: changed,
          ),
        );
        state = next;
        marks = {...marks, ...changed};
      });
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  // One writer at a time. A sync result waits for an answer being saved, and an
  // answer waits for a sync result, instead of either one failing.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> start(
    List<Question> questions, {
    String? label,
    String mode = 'practice',
  }) => change((s) {
    if (questions.isEmpty) throw StateError('선택한 범위에 문제가 없습니다.');
    archivePaperSession(s);
    // The unfinished paper comes back when this set is done.
    final before = s['mobileSession'];
    final paperId = before is Map
        ? before['paperId'] ?? before['returnTo']
        : null;
    s['mobileSession'] = {
      'ids': questions.map((q) => q.id).toList(),
      'index': 0,
      'revisions': {for (final q in questions) q.id: q.revision},
      'answers': <String, dynamic>{},
      'label': label,
      'mode': mode,
      'returnTo': ?paperId,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
  }, needs: questions);
  Future<void> answer(
    Question q,
    int selected,
    String confidence, {
    DateTime? now,
    int? elapsedMs,
  }) => change((s) {
    if (!canResume ||
        !q.canPractice ||
        selected < 0 ||
        selected >= q.options.length ||
        !['sure', 'unsure', 'unknown'].contains(confidence)) {
      throw StateError('이 문항을 채점할 수 없습니다.');
    }
    final current = s['mobileSession'] as Map;
    if (current['ids'][current['index']] != q.id ||
        current['answers'][q.id] != null) {
      throw StateError('이미 채점했거나 다른 문항입니다.');
    }
    final time = now ?? DateTime.now();
    final today = dayKey(time);
    final correct = q.key.contains(selected);
    final previous = s['progress'][q.id];
    final stage = correct && confidence == 'sure'
        ? (previous == null ? 0 : min((previous['stage'] as int) + 1, 4))
        : 0;
    final due = dayKey(
      DateTime(time.year, time.month, time.day + [1, 3, 7, 14, 30][stage]),
    );
    final attempt = {
      'id':
          'mobile-${time.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}',
      'at': time.millisecondsSinceEpoch,
      'questionId': q.id,
      'answer': selected,
      'correct': correct,
      'confidence': confidence,
      'day': today,
      'due': due,
      'contentRevision': q.data['contentRevision'] ?? 1,
      'gradingRevision': q.revision,
      if (elapsedMs != null && elapsedMs > 0 && elapsedMs <= 7200000)
        'elapsedMs': elapsedMs,
    };
    s['progress'][q.id] = {
      'stage': stage,
      'due': due,
      'correct': correct,
      'confidence': confidence,
      'wrongCount': (previous?['wrongCount'] ?? 0) + (correct ? 0 : 1),
      'count': ((previous?['count'] as int?) ?? 0) + 1,
      'lastStudied': today,
    };
    (s['attempts'] as List).add(attempt);
    if (current['paperId'] != null) {
      s['mobileResume'].remove(current['paperId']);
    }
    current['answers'][q.id] = attempt;
    current['updatedAt'] = time.millisecondsSinceEpoch;
    archivePaperSession(s);
  });
  Future<void> next() => change((s) {
    final current = s['mobileSession'] as Map;
    if ((current['index'] as int) + 1 >= current['ids'].length) {
      final paperId = current['paperId'];
      if (paperId is String) {
        s['mobilePaperSessions'].remove(paperId);
        s['mobileResume'].remove(paperId);
      }
      // Absent once that paper was finished or removed.
      s['mobileSession'] = paperId is String
          ? null
          : (s['mobilePaperSessions'] as Map)[current['returnTo']];
    } else {
      if (current['paperId'] != null) {
        s['mobileResume'].remove(current['paperId']);
      }
      current['index'] = (current['index'] as int) + 1;
      current['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
      archivePaperSession(s);
    }
  });
  Future<void> star(String id) => change((s) {
    final stars = s['bookmarks'] as List;
    stars.contains(id) ? stars.remove(id) : stars.add(id);
    (s['edits'] as Map)['star:$id'] = DateTime.now().millisecondsSinceEpoch;
  });
  @visibleForTesting
  Future<void> restore(String text) async {
    final incoming = parseState(text);
    await change((s) {
      s.clear();
      s.addAll(incoming);
    });
  }

  @visibleForTesting
  Future<void> mergeBackup(String text) async {
    final incoming = parseState(text);
    await change((s) {
      final previous = withoutRecovery(s);
      final merged = mergeStudyRecords(s, incoming);
      s.clear();
      s.addAll(merged);
      s['mobileBeforeMerge'] = previous;
    });
  }

  @visibleForTesting
  String export() =>
      const JsonEncoder.withIndent('  ').convert(withoutRecovery(state));
}
