import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html;
import 'package:sqflite/sqflite.dart';

import 'study_state.dart';
import 'study_merge.dart';
export 'study_state.dart';
export 'study_merge.dart';
part 'study_library.dart';
part 'study_mock.dart';

String dayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class Question {
  Question(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get subject => data['subjectId'] as String;
  String get prompt => data['prompt'] as String;
  String get body => data['bodyHtml'] as String;
  // Keep the original transcript intact. Only split the standalone answer
  // list. The indexed options can be abbreviated or lack passage underlines.
  late final presentation = _presentation();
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
  List<String> get options => (data['optionsHtml'] as List).cast<String>();
  List<int> get key => data['voided'] == true || data['answer'] == null
      ? []
      : ((data['acceptedAnswers'] as List?)?.cast<int>() ??
            [data['answer'] as int]);
  bool get official => data['kind'] == 'official';
  // The transcript has its own table, formula and image blocks.
  bool get structured => data['structured'] == true;
  // Library badges use any pending review; timed mocks only the subject's own.
  bool get reviewPending => data['partialReview'] != null;
  bool get subjectReviewPending => data['partialReview'] == 'subject';
  String get packPath => 'packs/${data['examType'] ?? 'sample'}/$subject.json';
  String get label => official
      ? '${data['examName']} · $year년 · ${data['number']}번'
      : '스마트 기출 자체 예제';
}

class QuestionBank {
  QuestionBank(
    this.version,
    this.subjects,
    this.questions, {
    this.tracks = const [],
    this.examRules = const {},
  });
  final String version;
  final List<Map<String, dynamic>> subjects;
  final List<Question> questions;
  final List<Map<String, dynamic>> tracks;
  final Map<String, dynamic> examRules;
  late final List<StudyPaper> papers = buildStudyPapers(this);
  late final paperById = {for (final paper in papers) paper.id: paper};
  late final paperForQuestion = {
    for (final paper in papers)
      for (final q in paper.questions) q.id: paper,
  };
  late final byId = {for (final q in questions) q.id: q};
  String subjectName(String id) =>
      subjects.firstWhere((s) => s['id'] == id)['name'] as String;

  // The index lists every question; its text lives in one pack per exam and
  // subject. All packs are still read at startup (mobile/BANK_SPLIT_DESIGN.md).
  static Future<QuestionBank> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final index = await _readBankFile(assets, 'index.json');
    if (index['schemaVersion'] != 2) {
      throw const FormatException('지원하지 않는 문제 자료입니다.');
    }
    final bank = QuestionBank(
      index['contentVersion'] as String,
      (index['subjects'] as List).cast<Map<String, dynamic>>(),
      _indexQuestions(index),
      tracks: ((index['tracks'] as List?) ?? []).cast<Map<String, dynamic>>(),
      examRules: (index['examRules'] as Map?)?.cast<String, dynamic>() ?? {},
    );
    final packs = <String, List<Question>>{};
    for (final q in bank.questions) {
      (packs[q.packPath] ??= []).add(q);
    }
    for (final entry in packs.entries) {
      final pack = await _readBankFile(assets, entry.key);
      final bodies = pack['questions'];
      if (pack['schemaVersion'] != index['schemaVersion'] ||
          pack['contentVersion'] != bank.version ||
          bodies is! Map<String, dynamic> ||
          bodies.length != entry.value.length) {
        throw FormatException('목록과 본문 자료가 다릅니다: ${entry.key}');
      }
      for (final q in entry.value) {
        final body = bodies[q.id];
        if (body is! Map<String, dynamic>) {
          throw FormatException('문항 본문이 없습니다: ${q.id}');
        }
        q.data.addAll(body);
      }
    }
    return bank;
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

abstract class StudyStorage {
  Future<String?> read();
  Future<void> write(String value);
  Future<String?> readGuestId();
  Future<void> writeGuestId(String value);
  Future<int?> readLastBackupAt();
  Future<void> writeLastBackupAt(int value);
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
  static Future<SqliteStudyStorage> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final selectedFactory = factory ?? databaseFactory;
    final selectedPath = path ?? '${await getDatabasesPath()}/gongbu.db';
    final db = await selectedFactory.openDatabase(
      selectedPath,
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
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              'CREATE TABLE local_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
            );
          }
        },
      ),
    );
    return SqliteStudyStorage(db);
  }

  @override
  Future<String?> read() async {
    final rows = await database.query('state', where: 'id = ?', whereArgs: [1]);
    return rows.isEmpty ? null : rows.first['payload'] as String;
  }

  @override
  Future<void> write(String value) => database.transaction((txn) async {
    await txn.insert('state', {
      'id': 1,
      'payload': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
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
  Future<int?> readLastBackupAt() async {
    final rows = await database.query(
      'local_metadata',
      where: 'key = ?',
      whereArgs: ['last_backup_at'],
    );
    return rows.isEmpty ? null : int.tryParse(rows.first['value'] as String);
  }

  @override
  Future<void> writeLastBackupAt(int value) async {
    await database.insert('local_metadata', {
      'key': 'last_backup_at',
      'value': '$value',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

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
  StudyController(this.storage, this.bank, this.state, this.guestId);
  final StudyStorage storage;
  final QuestionBank bank;
  Map<String, dynamic> state;
  // Device identity is held separately from portable learning data. Importing
  // another backup must never import its guest or future account credentials.
  final String guestId;
  bool busy = false;
  int? lastBackupAt;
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
    final saved = await storage.read();
    final parsed = saved == null ? initialState() : parseState(saved);
    var guestId = await storage.readGuestId();
    if (guestId == null) {
      guestId =
          'guest-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
      await storage.writeGuestId(guestId);
    }
    final controller = StudyController(storage, bank, parsed, guestId);
    controller.lastBackupAt = await storage.readLastBackupAt();
    controller.guestEntryAccepted = await storage.readGuestEntryAccepted();
    controller.googleEntryPreferred = await storage.readGoogleEntryPreferred();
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

  Future<void> change(void Function(Map<String, dynamic>) update) async {
    if (busy) throw StateError('기록을 저장하고 있습니다.');
    busy = true;
    notifyListeners();
    try {
      final next = jsonDecode(jsonEncode(state)) as Map<String, dynamic>;
      update(next);
      // Publish the UI state only after SQLite has committed successfully.
      await storage.write(jsonEncode(next));
      state = next;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> start(
    List<Question> questions, {
    String? label,
    String mode = 'practice',
  }) => change((s) {
    if (questions.isEmpty) throw StateError('선택한 범위에 문제가 없습니다.');
    archivePaperSession(s);
    s['mobileSession'] = {
      'ids': questions.map((q) => q.id).toList(),
      'index': 0,
      'revisions': {for (final q in questions) q.id: q.revision},
      'answers': <String, dynamic>{},
      'label': label,
      'mode': mode,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
  });
  Future<void> answer(
    Question q,
    int selected,
    String confidence, {
    DateTime? now,
    int? elapsedMs,
  }) => change((s) {
    if (!canResume ||
        q.key.isEmpty ||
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
      'count': ((previous?['count'] as int?) ?? 0) + 1,
      'lastStudied': today,
    };
    (s['attempts'] as List).add(attempt);
    current['answers'][q.id] = attempt;
    current['updatedAt'] = time.millisecondsSinceEpoch;
    archivePaperSession(s);
  });
  Future<void> next() => change((s) {
    final current = s['mobileSession'] as Map;
    if ((current['index'] as int) + 1 >= current['ids'].length) {
      final paperId = current['paperId'];
      if (paperId is String) (s['mobilePaperSessions'] as Map).remove(paperId);
      s['mobileSession'] = null;
    } else {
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
  Future<void> restore(String text) async {
    final incoming = parseState(text);
    await change((s) {
      s.clear();
      s.addAll(incoming);
    });
  }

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

  AccountMergePlan prepareAccountMerge({
    required String account,
    required int revision,
    required Map<String, dynamic>? remoteState,
  }) {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(account) ||
        revision < 0 ||
        (revision == 0) != (remoteState == null)) {
      throw const FormatException('계정의 학습 기록을 다시 확인해 주세요.');
    }
    final merged = remoteState == null
        ? parseState(jsonEncode(state))
        : mergeStudyRecords(state, remoteState);
    final payload = jsonEncode(accountRecords(merged));
    if (utf8.encode(payload).length > 1048576) {
      throw const FormatException(
        '계정에 합칠 수 있는 기록 용량을 초과했습니다. 기기의 원본과 백업을 유지해 주세요.',
      );
    }
    return AccountMergePlan(
      account: account,
      revision: revision,
      guestId: guestId,
      mutationId:
          'merge-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}',
      sourceJson: jsonEncode(state),
      mergedJson: payload,
    );
  }

  String export() =>
      const JsonEncoder.withIndent('  ').convert(withoutRecovery(state));
}
