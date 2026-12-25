import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

String dayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class Question {
  Question(this.data);
  final Map<String, dynamic> data;
  String get id => data['id'] as String;
  String get subject => data['subjectId'] as String;
  String get prompt => data['prompt'] as String;
  String get body => data['bodyHtml'] as String;
  int get year => (data['year'] as int?) ?? 0;
  int get revision => (data['gradingRevision'] as int?) ?? 1;
  List<String> get options => (data['optionsHtml'] as List).cast<String>();
  List<int> get key => data['voided'] == true || data['answer'] == null
      ? []
      : ((data['acceptedAnswers'] as List?)?.cast<int>() ??
            [data['answer'] as int]);
  bool get official => data['kind'] == 'official';
  String get label => official
      ? '${data['examName']} · $year년 · ${data['number']}번'
      : '공:부 자체 예제';
}

class QuestionBank {
  QuestionBank(this.version, this.subjects, this.questions);
  final String version;
  final List<Map<String, dynamic>> subjects;
  final List<Question> questions;
  late final byId = {for (final q in questions) q.id: q};
  String subjectName(String id) =>
      subjects.firstWhere((s) => s['id'] == id)['name'] as String;
  static Future<QuestionBank> load() async {
    final raw = jsonDecode(
      await rootBundle.loadString('assets/bank/questions.json'),
    ) as Map<String, dynamic>;
    if (raw['schemaVersion'] != 1) {
      throw const FormatException('지원하지 않는 문제 자료입니다.');
    }
    return QuestionBank(
      raw['contentVersion'] as String,
      (raw['subjects'] as List).cast<Map<String, dynamic>>(),
      (raw['questions'] as List)
          .map((q) => Question(q as Map<String, dynamic>))
          .toList(),
    );
  }
}

abstract class StudyStorage {
  Future<String?> read();
  Future<void> write(String value);
}

class SqliteStudyStorage implements StudyStorage {
  SqliteStudyStorage(this.database);
  final Database database;
  static Future<SqliteStudyStorage> open() async {
    final folder = await getDatabasesPath();
    final db = await openDatabase(
      '$folder/gongbu.db',
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE state (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)',
        );
      },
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
}

Map<String, dynamic> initialState() => {
  'version': 1,
  'settings': {
    'name': '수험생',
    'programId': 'civil-service',
    'trackId': 'general-admin-9',
    'year': 2027,
    'dailyGoal': 10,
    'targetScore': 85,
    'targetDate': '',
    'historyCertified': false,
  },
  'progress': <String, dynamic>{},
  'attempts': <dynamic>[],
  'bookmarks': <dynamic>[],
  'focus': <dynamic>[],
  'edits': <String, dynamic>{},
  'studySpaces': <String, dynamic>{},
  'session': null,
  'mock': null,
  'handoff': null,
  'handoffAt': 0,
};

// Preserve unknown web fields on round trips. Mobile checkpoints have a separate
// key and never replace web sessions, mocks, annotations or account settings.
Map<String, dynamic> parseState(String value) {
  if (value.length > 20 * 1024 * 1024) {
    throw const FormatException('20MB 이하의 백업을 선택해 주세요.');
  }
  final raw = jsonDecode(value);
  if (raw is! Map<String, dynamic> ||
      raw['version'] != 1 ||
      raw['settings'] is! Map ||
      raw['progress'] is! Map ||
      raw['attempts'] is! List ||
      raw['bookmarks'] is! List) {
    throw const FormatException('공:부 학습 백업 형식이 아닙니다.');
  }
  final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  for (final item in (raw['progress'] as Map).entries) {
    final p = item.value;
    if (item.key is! String ||
        p is! Map ||
        p['stage'] is! int ||
        p['stage'] < 0 ||
        p['stage'] > 4 ||
        p['due'] is! String ||
        !date.hasMatch(p['due']) ||
        p['count'] is! int ||
        p['correct'] is! bool) {
      throw const FormatException('손상된 복습 기록입니다.');
    }
  }
  for (final a in raw['attempts']) {
    if (a is! Map ||
        a['questionId'] is! String ||
        a['correct'] is! bool ||
        a['day'] is! String ||
        !date.hasMatch(a['day']) ||
        !['sure', 'unsure', 'unknown'].contains(a['confidence'])) {
      throw const FormatException('손상된 풀이 기록입니다.');
    }
  }
  if (!(raw['bookmarks'] as List).every((id) => id is String)) {
    throw const FormatException('손상된 즐겨찾기입니다.');
  }
  if (raw['edits'] != null && raw['edits'] is! Map) {
    throw const FormatException('손상된 설정 이력입니다.');
  }
  final settings = {
    ...initialState()['settings'] as Map<String, dynamic>,
    ...raw['settings'] as Map<String, dynamic>,
  };
  if (![5, 10, 20, 30].contains(settings['dailyGoal'])) {
    settings['dailyGoal'] = 10;
  }
  if (settings['name'] is! String) settings['name'] = '수험생';
  raw['settings'] = settings;
  raw['edits'] ??= <String, dynamic>{};
  if (raw['mobileSession'] != null) {
    final s = raw['mobileSession'];
    if (s is! Map ||
        s['ids'] is! List ||
        !(s['ids'] as List).every((id) => id is String) ||
        s['index'] is! int ||
        s['index'] < 0 ||
        s['index'] >= s['ids'].length ||
        s['revisions'] is! Map ||
        s['answers'] is! Map) {
      throw const FormatException('손상된 앱 이어 풀기 기록입니다.');
    }
    if ((s['ids'] as List).toSet().length != s['ids'].length ||
        !(s['ids'] as List).every(
          (id) => s['revisions'][id] is int && s['revisions'][id] > 0,
        )) {
      throw const FormatException('손상된 앱 문항 버전입니다.');
    }
    for (final entry in (s['answers'] as Map).entries) {
      final a = entry.value;
      if (!s['ids'].contains(entry.key) ||
          a is! Map ||
          a['questionId'] != entry.key ||
          a['answer'] is! int ||
          a['answer'] < 0 ||
          a['answer'] > 4 ||
          a['correct'] is! bool ||
          !['sure', 'unsure', 'unknown'].contains(a['confidence'])) {
        throw const FormatException('손상된 앱 답안입니다.');
      }
    }
  }
  return {...initialState(), ...raw};
}

class StudyController extends ChangeNotifier {
  StudyController(this.storage, this.bank, this.state);
  final StudyStorage storage;
  final QuestionBank bank;
  Map<String, dynamic> state;
  bool busy = false;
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
    return StudyController(
      storage,
      bank,
      saved == null ? initialState() : parseState(saved),
    );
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

  Future<void> start(List<Question> questions) => change((s) {
    if (questions.isEmpty) throw StateError('선택한 범위에 문제가 없습니다.');
    s['mobileSession'] = {
      'ids': questions.map((q) => q.id).toList(),
      'index': 0,
      'revisions': {for (final q in questions) q.id: q.revision},
      'answers': <String, dynamic>{},
    };
  });
  Future<void> answer(
    Question q,
    int selected,
    String confidence, {
    DateTime? now,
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
  });
  Future<void> next() => change((s) {
    final current = s['mobileSession'] as Map;
    if ((current['index'] as int) + 1 >= current['ids'].length) {
      s['mobileSession'] = null;
    } else {
      current['index'] = (current['index'] as int) + 1;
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

  String export() => const JsonEncoder.withIndent('  ').convert(state);
}
