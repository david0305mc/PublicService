import 'dart:convert';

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
    throw const FormatException('스마트 기출 학습 백업 형식이 아닙니다.');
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
