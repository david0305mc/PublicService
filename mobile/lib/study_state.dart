import 'dart:convert';

import 'sync_items.dart' show validSyncValue;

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
  'mobileLibrary': <String, dynamic>{},
  'mobilePaperSessions': <String, dynamic>{},
  'mobileMock': null,
  'mobileMockHistory': <dynamic>[],
  'mobileMockArchive': <dynamic>[],
  'mobileMockSummaries': <String, dynamic>{},
  'mobileResume': <String, dynamic>{},
  'mobileDays': <String, dynamic>{},
  'mobilePoints': <String, dynamic>{},
};

// Preserve unknown web fields on round trips. Mobile checkpoints have a separate
// key and never replace web sessions, mocks, annotations or account settings.
Map<String, dynamic> parseState(String value) {
  if (value.length > 20 * 1024 * 1024) {
    throw const FormatException('학습 기록이 20MB를 초과했습니다.');
  }
  final raw = jsonDecode(value);
  if (raw is! Map<String, dynamic> ||
      raw['version'] != 1 ||
      raw['settings'] is! Map ||
      raw['progress'] is! Map ||
      raw['attempts'] is! List ||
      raw['bookmarks'] is! List) {
    throw const FormatException('스마트 기출 학습 기록 형식이 아닙니다.');
  }
  validateDrivingRuns(raw['mobileDrivingRuns']);
  final practice = raw['mobilePaperResults'];
  if (practice != null) {
    if (practice is! Map || practice.length > 10000) {
      throw const FormatException('기출 연습 기록 형식 오류');
    }
    for (final row in practice.entries) {
      final value = row.value;
      if (row.key.length > 180 ||
          value is! Map ||
          value['at'] is! int ||
          value['at'] < 0 ||
          value['choice'] is! int ||
          value['choice'] < 0 ||
          value['choice'] > 4) {
        throw const FormatException('기출 연습 답안 오류');
      }
    }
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
  final errors = <String, int>{};
  for (final a in raw['attempts']) {
    if (a is! Map ||
        a['questionId'] is! String ||
        a['correct'] is! bool ||
        a['day'] is! String ||
        !date.hasMatch(a['day']) ||
        !['sure', 'unsure', 'unknown'].contains(a['confidence'])) {
      throw const FormatException('손상된 풀이 기록입니다.');
    }
    if (!a['correct']) {
      errors[a['questionId']] = (errors[a['questionId']] ?? 0) + 1;
    }
    if (a['elapsedMs'] != null &&
        (a['elapsedMs'] is! int ||
            a['elapsedMs'] <= 0 ||
            a['elapsedMs'] > 7200000)) {
      throw const FormatException('손상된 풀이 시간입니다.');
    }
  }
  for (final e in (raw['progress'] as Map).entries) {
    final p = e.value;
    if (p['wrongCount'] == null && errors.containsKey(e.key)) {
      p['wrongCount'] = errors[e.key]!.clamp(
        0,
        p['count'] < 0 ? 0 : p['count'],
      );
    }
    if (p['wrongCount'] != null &&
        (p['wrongCount'] is! int ||
            p['wrongCount'] < 0 ||
            p['wrongCount'] > p['count'])) {
      throw const FormatException('손상된 오답 횟수입니다.');
    }
  }
  for (final e in {'mobileDays': 'day', 'mobileResume': 'resume'}.entries) {
    final rows = raw[e.key];
    if (rows != null &&
        (rows is! Map ||
            rows.entries.any(
              (r) =>
                  r.value == null ||
                  !validSyncValue('${e.value}:${r.key}', r.value),
            ))) {
      throw const FormatException('손상된 학습 요약입니다.');
    }
  }
  if (!(raw['bookmarks'] as List).every((id) => id is String)) {
    throw const FormatException('손상된 즐겨찾기입니다.');
  }
  if (raw['edits'] != null &&
      (raw['edits'] is! Map ||
          !(raw['edits'] as Map).values.every((v) => v is int && v >= 0))) {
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
  if ((raw['focus'] != null && raw['focus'] is! List) ||
      (raw['studySpaces'] != null && raw['studySpaces'] is! Map) ||
      (raw['handoffAt'] != null &&
          (raw['handoffAt'] is! int || raw['handoffAt'] < 0))) {
    throw const FormatException('손상된 학습 기록입니다.');
  }
  raw['focus'] ??= <dynamic>[];
  raw['studySpaces'] ??= <String, dynamic>{};
  raw['handoffAt'] ??= 0;
  _validateCheckpoint(raw['mobileSession']);
  validateTimedMock(raw['mobileMock']);
  raw['mobileMockArchive'] ??= <dynamic>[];
  if (raw['mobileMockArchive'] is! List ||
      raw['mobileMockArchive'].length > 5000) {
    throw const FormatException('손상된 모의고사 보관함입니다.');
  }
  for (final draft in raw['mobileMockArchive']) {
    validateTimedMock(draft);
    if (draft == null ||
        draft['archivedAt'] is! int ||
        draft['archivedAt'] < 0) {
      throw const FormatException('손상된 보관 답안입니다.');
    }
  }
  raw['mobileMockHistory'] ??= <dynamic>[];
  if (raw['mobileMockHistory'] is! List ||
      raw['mobileMockHistory'].length > 5000) {
    throw const FormatException('손상된 모의고사 이력입니다.');
  }
  final mockIds = <String>{};
  for (final result in raw['mobileMockHistory']) {
    validateTimedMock(result, finished: true);
    if (!mockIds.add(result['id'] as String)) {
      throw const FormatException('중복된 모의고사 이력입니다.');
    }
  }
  // Scores from another phone, without the chosen answers.
  final summaries = raw['mobileMockSummaries'] ??= <String, dynamic>{};
  if (summaries is! Map ||
      summaries.length > 5000 ||
      !summaries.entries.every(
        (e) => e.value != null && validSyncValue('mock:${e.key}', e.value),
      )) {
    throw const FormatException('손상된 모의고사 점수 기록입니다.');
  }
  final points = raw['mobilePoints'] ??= <String, dynamic>{};
  if (points is! Map ||
      points.length > 20000 ||
      !points.entries.every(
        (e) => validSyncValue('points:${e.key}', e.value),
      )) {
    throw const FormatException('손상된 학습 포인트 기록입니다.');
  }
  for (final key in ['mobileLibrary', 'mobilePaperSessions']) {
    if (raw[key] != null &&
        (raw[key] is! Map || (raw[key] as Map).length > 5000)) {
      throw const FormatException('손상된 내 책장 기록입니다.');
    }
    raw[key] ??= <String, dynamic>{};
  }
  for (final entry in (raw['mobileLibrary'] as Map).entries) {
    final value = entry.value;
    if (entry.key is! String ||
        entry.key.length > 240 ||
        value is! Map ||
        value['saved'] is! bool ||
        value['updatedAt'] is! int ||
        value['updatedAt'] < 0) {
      throw const FormatException('손상된 내 책장 항목입니다.');
    }
  }
  for (final entry in (raw['mobilePaperSessions'] as Map).entries) {
    if (entry.key is! String ||
        entry.value is! Map ||
        entry.value['paperId'] != entry.key) {
      throw const FormatException('손상된 시험지 이어 풀기입니다.');
    }
    _validateCheckpoint(entry.value);
  }
  if (settings['mobileExamConfigured'] != null &&
      settings['mobileExamConfigured'] is! bool) {
    throw const FormatException('손상된 내 시험 설정입니다.');
  }
  final sources = settings['mobileExamSources'];
  if (sources != null &&
      (sources is! List ||
          sources.length > 30 ||
          !sources.every((v) => v is String && v.length <= 60))) {
    throw const FormatException('손상된 시행처 설정입니다.');
  }
  _upgradeExpandedPaper(raw['mobileSession']);
  for (final saved in (raw['mobilePaperSessions'] as Map).values) {
    _upgradeExpandedPaper(saved);
  }
  return {...initialState(), ...raw};
}

/// Mock exams of a 9급 track, named after its entry in the exam rules.
const civilMockProfile = 'civil-choice';

void validateTimedMock(dynamic m, {bool finished = false}) {
  if (m == null && !finished) return;
  Never invalid() => throw const FormatException('손상된 시간제 모의고사 기록입니다.');
  if (m is! Map ||
      m['id'] is! String ||
      m['title'] is! String ||
      m['paperId'] is! String ||
      ![
        'realtor-stage1',
        'realtor-stage2',
        'hann-advanced',
        'hann-basic',
        'industrial-safety-written',
        'electrical-engineer-written',
        'electrical-craftsman-written',
        civilMockProfile,
      ].contains(m['profile']) ||
      m['ids'] is! List ||
      m['ids'].isEmpty ||
      m['ids'].length > 200 ||
      !m['ids'].every((v) => v is String) ||
      m['ids'].toSet().length != m['ids'].length ||
      m['index'] is! int ||
      m['index'] < 0 ||
      m['index'] >= m['ids'].length ||
      m['revisions'] is! Map ||
      m['answers'] is! Map ||
      m['flags'] is! List ||
      m['durationMs'] is! int ||
      m['durationMs'] <= 0 ||
      m['durationMs'] >
          (m['profile'] == 'industrial-safety-written' ? 10800000 : 9000000) ||
      m['remainingMs'] is! int ||
      m['remainingMs'] < 0 ||
      m['remainingMs'] > m['durationMs'] ||
      m['startedAt'] is! int ||
      m['startedAt'] < 0 ||
      m['updatedAt'] is! int ||
      m['updatedAt'] < 0 ||
      (m['runningSince'] != null &&
          (m['runningSince'] is! int || m['runningSince'] < 0))) {
    invalid();
  }
  for (final id in m['ids']) {
    if (m['revisions'][id] is! int || m['revisions'][id] <= 0) invalid();
  }
  for (final entry in m['answers'].entries) {
    if (!m['ids'].contains(entry.key) ||
        entry.value is! int ||
        entry.value < 0 ||
        entry.value > 4) {
      invalid();
    }
  }
  if (!m['flags'].every((id) => m['ids'].contains(id) == true) ||
      m['flags'].toSet().length != m['flags'].length) {
    invalid();
  }
  if (finished) {
    if (m['finishedAt'] is! int ||
        m['finishedAt'] < 0 ||
        m['expired'] is! bool ||
        m['runningSince'] != null ||
        m['results'] is! Map ||
        m['subjects'] is! Map ||
        m['score'] is! num ||
        !(m['score'] as num).isFinite ||
        m['score'] < 0 ||
        m['score'] > 100 ||
        m['thresholdMet'] is! bool ||
        m['results'].length != m['ids'].length) {
      invalid();
    }
    for (final id in m['ids']) {
      final row = m['results'][id];
      if (row is! Map ||
          row['questionId'] != id ||
          row['subject'] is! String ||
          row['correct'] is! bool ||
          (row['answer'] != null &&
              (row['answer'] is! int ||
                  row['answer'] < 0 ||
                  row['answer'] > 4)) ||
          row['key'] is! List ||
          row['key'].isEmpty ||
          !row['key'].every((v) => v is int && v >= 0 && v < 5)) {
        invalid();
      }
    }
    for (final bucket in m['subjects'].values) {
      if (bucket is! Map ||
          bucket['score'] is! num ||
          !(bucket['score'] as num).isFinite ||
          bucket['score'] < 0 ||
          bucket['score'] > 100 ||
          bucket['total'] is! int ||
          bucket['total'] <= 0 ||
          bucket['correct'] is! int ||
          bucket['correct'] < 0 ||
          bucket['correct'] > bucket['total']) {
        invalid();
      }
    }
  }
}

void _validateCheckpoint(dynamic s) {
  if (s != null) {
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
  if (s != null &&
      ((s['label'] != null && s['label'] is! String) ||
          (s['mode'] != null && s['mode'] is! String))) {
    throw const FormatException('손상된 학습 제목입니다.');
  }
  if (s != null &&
      ((s['paperId'] != null && s['paperId'] is! String) ||
          (s['updatedAt'] != null &&
              (s['updatedAt'] is! int || s['updatedAt'] < 0)))) {
    throw const FormatException('손상된 시험지 이어 풀기입니다.');
  }
}

// Keep the current question in active and archived 19-question papers.
void _upgradeExpandedPaper(dynamic session) {
  if (session == null || session['mode'] != 'paper') return;
  final paper = session['paperId'];
  final String prefix;
  final int offset;
  if (paper == 'national-9-2021::mechanics::${Uri.encodeComponent('나')}') {
    prefix = 'official-2021-national-mechanics-';
    offset = 6;
  } else if (paper ==
      'national-9-2026::management::${Uri.encodeComponent('가')}') {
    prefix = 'official-2026-national-management-';
    offset = 13;
  } else {
    return;
  }
  final ids = session['ids'] as List;
  if (ids.length != 19) return;
  String id(int index) => '$prefix${(index + 1).toString().padLeft(2, '0')}';
  for (var i = 0; i < ids.length; i++) {
    if (ids[i] != id(i < offset ? i : i + 1)) return;
  }
  final added = id(offset);
  ids.insert(offset, added);
  session['revisions'][added] = 1;
  if (session['index'] >= offset) session['index']++;
}

/// Driving practice uses one or two simultaneous answers. The traditional
/// mock format's integer answer cannot represent these, so keep it intact.
void validateDrivingRuns(dynamic runs) {
  if (runs == null) return;
  Never invalid() => throw const FormatException('운전면허 연습 기록을 확인해 주세요.');
  if (runs is! Map || runs.length > 5000) invalid();
  for (final e in runs.entries) {
    final r = e.value;
    if (e.key is! String ||
        !RegExp(r'^drive-\d+-\d+$').hasMatch(e.key) ||
        r is! Map ||
        r['id'] != e.key ||
        r['edition'] != '2026-11-30' ||
        r['pictures'] is! bool ||
        r['numbers'] is! List ||
        r['numbers'].length != 40 ||
        r['numbers'].toSet().length != 40 ||
        !r['numbers'].every((n) => n is int && n > 0 && n <= 1136) ||
        r['answers'] is! Map ||
        r['answers'].length > 40 ||
        r['flags'] is! List ||
        r['flags'].length > 40 ||
        r['flags'].toSet().length != r['flags'].length ||
        !r['flags'].every((n) => n is int && r['numbers'].contains(n)) ||
        r['index'] is! int ||
        r['index'] < 0 ||
        r['index'] >= 40 ||
        r['remainingMs'] is! int ||
        r['remainingMs'] < 0 ||
        r['remainingMs'] > 2400000 ||
        r['updatedAt'] is! int ||
        r['startedAt'] is! int) {
      invalid();
    }
    for (final key in [
      'startedAt',
      'updatedAt',
      'runningSince',
      'finishedAt',
    ]) {
      final stamp = r[key];
      if (stamp != null &&
          (stamp is! int || stamp < 0 || stamp > 8640000000000000)) {
        invalid();
      }
    }
    for (final a in (r['answers'] as Map).entries) {
      final choices = a.value;
      if (a.key is! String ||
          !r['numbers'].any((n) => '$n' == a.key) ||
          choices is! List ||
          choices.isEmpty ||
          choices.length > 2 ||
          choices.toSet().length != choices.length ||
          !choices.every((v) => v is int && v >= 1 && v <= 5)) {
        invalid();
      }
    }
    if (r['finishedAt'] != null &&
        (r['runningSince'] != null ||
            r['right'] is! int ||
            r['right'] < 0 ||
            r['right'] > 40)) {
      invalid();
    }
  }
}
