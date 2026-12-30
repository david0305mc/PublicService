import 'study_state.dart';

/// When an item last changed, and whether the server still has to receive it.
class SyncMark {
  const SyncMark(this.changedAt, {this.dirty = true});
  final int changedAt;
  final bool dirty;
}

/// One changed item. [value] is null when the item was deleted.
class SyncItem {
  const SyncItem(this.item, this.value, this.changedAt);
  final String item;
  final Object? value;
  final int changedAt;
  Map<String, dynamic> toJson() => {
    'item': item,
    'value': value,
    'changedAt': changedAt,
  };
}

// The learner's name is deliberately missing: it never leaves the phone.
const _settingKeys = [
  'programId',
  'trackId',
  'year',
  'dailyGoal',
  'targetScore',
  'targetDate',
  'historyCertified',
  'mobileExamConfigured',
  'mobileExamSources',
];
const _confidences = ['sure', 'unsure', 'unknown'];

bool _whole(Object? v, int max) => v is int && v >= 0 && v <= max;
bool _number(Object? v, num max) =>
    v is num && v.isFinite && v >= 0 && v <= max;
bool _text(Object? v, int max) => v is String && v.length <= max;
bool _day(Object? v) {
  if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return false;
  // DateTime.parse accepts 2026-13-40 and moves it to a later month.
  return DateTime.tryParse('${v}T00:00:00Z')?.toIso8601String().startsWith(v) ??
      false;
}

/// The same rules as backend/src/sync.js. Records that break them stay on the
/// phone instead of blocking every other record in the same request.
bool validSyncValue(String item, Object? v) {
  final split = item.indexOf(':');
  if (split < 1 || item.length > 260) return false;
  final key = item.substring(split + 1);
  if (key.isEmpty || RegExp(r'[\s\x00-\x1f\x7f-\x9f]').hasMatch(key)) {
    return false;
  }
  switch (item.substring(0, split)) {
    case 'star' || 'paper':
      return v == null || v == true;
    case 'review':
      return v == null ||
          v is Map &&
              _whole(v['s'], 4) &&
              _day(v['d']) &&
              v['c'] is bool &&
              _confidences.contains(v['f']) &&
              _whole(v['n'], 1000000) &&
              (v['l'] == null || _day(v['l']));
    case 'setting':
      if (!_settingKeys.contains(key)) return false;
      if (v == null) return true;
      return switch (key) {
        'programId' || 'trackId' => _text(v, 80),
        'year' => _whole(v, 9999),
        'dailyGoal' => _whole(v, 1000),
        'targetScore' => _number(v, 1000),
        'targetDate' => _text(v, 20),
        'historyCertified' || 'mobileExamConfigured' => v is bool,
        _ => v is List && v.length <= 30 && v.every((s) => _text(s, 60)),
      };
    case 'mock':
      return v == null ||
          v is Map &&
              _text(v['title'], 200) &&
              _text(v['profile'], 60) &&
              _text(v['paperId'], 240) &&
              _whole(v['finishedAt'], 1 << 52) &&
              _number(v['score'], 100) &&
              v['thresholdMet'] is bool &&
              v['expired'] is bool &&
              _whole(v['usedMs'], 9000000) &&
              v['subjects'] is Map &&
              (v['subjects'] as Map).length <= 20 &&
              (v['subjects'] as Map).entries.every((e) {
                final s = e.value;
                return _text(e.key, 80) &&
                    s is Map &&
                    _number(s['score'], 100) &&
                    _whole(s['total'], 200) &&
                    _whole(s['correct'], s['total'] as int);
              });
  }
  return false;
}

Map<String, dynamic> _reviewValue(Map p) => {
  's': p['stage'],
  'd': p['due'],
  'c': p['correct'],
  'f': _confidences.contains(p['confidence']) ? p['confidence'] : 'unsure',
  'n': p['count'],
  if (p['lastStudied'] != null) 'l': p['lastStudied'],
};

/// The score line of a finished mock exam. The chosen answers are left out.
Map<String, dynamic> mockSummary(Map m) => {
  'title': m['title'],
  'profile': m['profile'],
  'paperId': m['paperId'],
  'finishedAt': m['finishedAt'],
  'score': m['score'],
  'thresholdMet': m['thresholdMet'],
  'expired': m['expired'],
  'usedMs': (m['durationMs'] as int) - (m['remainingMs'] as int),
  'subjects': {
    for (final e in (m['subjects'] as Map).entries)
      e.key: {
        'score': e.value['score'],
        'total': e.value['total'],
        'correct': e.value['correct'],
      },
  },
};

/// Every record that can be synced, by item name.
Map<String, Object> syncItems(Map<String, dynamic> state) {
  final items = <String, Object>{
    for (final e in (state['mobileMockSummaries'] as Map).entries)
      'mock:${e.key}': e.value as Object,
    for (final m in state['mobileMockHistory'] as List)
      'mock:${m['id']}': mockSummary(m as Map),
    for (final e in (state['progress'] as Map).entries)
      'review:${e.key}': _reviewValue(e.value as Map),
    for (final id in state['bookmarks'] as List) 'star:$id': true,
    for (final e in (state['mobileLibrary'] as Map).entries)
      if (e.value['saved'] == true) 'paper:${e.key}': true,
    for (final key in _settingKeys)
      if (state['settings'][key] != null)
        'setting:$key': state['settings'][key] as Object,
  };
  return items..removeWhere((item, value) => !validSyncValue(item, value));
}

/// Numbers compare by value: the server returns 80 for a stored 80.0.
bool sameSyncValue(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.entries.every(
          (e) => b.containsKey(e.key) && sameSyncValue(e.value, b[e.key]),
        );
  }
  if (a is List && b is List) {
    return a.length == b.length &&
        Iterable<int>.generate(a.length)
            .every((i) => sameSyncValue(a[i], b[i]));
  }
  return a == b;
}

/// New marks for everything that differs between two states. A later change to
/// the same item always gets a later time, even if the phone clock went back.
Map<String, SyncMark> changedMarks(
  Map<String, dynamic> before,
  Map<String, dynamic> after,
  Map<String, SyncMark> marks,
  int now,
) {
  final a = syncItems(before);
  final b = syncItems(after);
  return {
    for (final item in {...a.keys, ...b.keys})
      if (!sameSyncValue(a[item], b[item]))
        item: SyncMark(
          (marks[item]?.changedAt ?? 0) >= now
              ? marks[item]!.changedAt + 1
              : now,
        ),
  };
}

/// Times for records made before marks existed. They are derived from the
/// records themselves, so nothing has to be written when the app is updated.
Map<String, SyncMark> derivedMarks(Map<String, dynamic> state) {
  final edits = state['edits'] as Map;
  final defaults = initialState()['settings'] as Map;
  final answered = <String, int>{};
  for (final a in state['attempts'] as List) {
    final at = a['at'];
    if (at is int && at > (answered[a['questionId']] ?? 0)) {
      answered[a['questionId'] as String] = at;
    }
  }
  int positive(Object? v) => v is int && v > 0 ? v : 1;
  final result = <String, SyncMark>{};
  for (final e in syncItems(state).entries) {
    final split = e.key.indexOf(':');
    final key = e.key.substring(split + 1);
    final value = e.value;
    switch (e.key.substring(0, split)) {
      case 'review':
        final day = (value as Map)['l'];
        final dayTime = day == null
            ? 1
            : DateTime.parse('${day}T00:00:00').millisecondsSinceEpoch;
        final at = answered[key] ?? 0;
        result[e.key] = SyncMark(positive(at > dayTime ? at : dayTime));
      case 'star':
        result[e.key] = SyncMark(positive(edits['star:$key']));
      case 'paper':
        result[e.key] = SyncMark(
          positive(state['mobileLibrary'][key]['updatedAt']),
        );
      case 'mock':
        result[e.key] = SyncMark(positive((value as Map)['finishedAt']));
      case 'setting':
        // An untouched default must not replace a choice made elsewhere.
        if (edits['setting:$key'] != null ||
            !sameSyncValue(value, defaults[key])) {
          result[e.key] = SyncMark(positive(edits['setting:$key']));
        }
    }
  }
  return result;
}

/// Writes one item into [state], which the caller owns and has copied.
void applySyncItem(
  Map<String, dynamic> state,
  String item,
  Object? value,
  int changedAt,
) {
  final split = item.indexOf(':');
  final key = item.substring(split + 1);
  switch (item.substring(0, split)) {
    case 'review':
      final progress = state['progress'] as Map;
      if (value is! Map) {
        progress.remove(key);
      } else {
        progress[key] = {
          ...?progress[key] as Map?,
          'stage': value['s'],
          'due': value['d'],
          'correct': value['c'],
          'confidence': value['f'],
          'count': value['n'],
          'lastStudied': ?value['l'],
        };
      }
    case 'star':
      final stars = state['bookmarks'] as List;
      stars.remove(key);
      if (value == true) stars.add(key);
      if (changedAt > 0) state['edits'][item] = changedAt;
    case 'paper':
      final library = state['mobileLibrary'] as Map;
      if (library[key] == null && (value == null || library.length >= 5000)) {
        return;
      }
      library[key] = {
        ...?library[key] as Map?,
        'saved': value == true,
        'updatedAt': changedAt,
      };
    case 'setting':
      value == null
          ? state['settings'].remove(key)
          : state['settings'][key] = value;
      if (changedAt > 0) state['edits'][item] = changedAt;
    case 'mock':
      final history = state['mobileMockHistory'] as List;
      final summaries = state['mobileMockSummaries'] as Map;
      if (value == null) {
        history.removeWhere((m) => m['id'] == key);
        summaries.remove(key);
      } else if (!history.any((m) => m['id'] == key) &&
          (summaries.containsKey(key) || summaries.length < 5000)) {
        summaries[key] = value;
      }
  }
}

/// Whether there is anything a learner would miss. Settings alone do not count.
bool hasStudyRecords(Map<String, dynamic> state) =>
    (state['attempts'] as List).isNotEmpty ||
    (state['progress'] as Map).isNotEmpty ||
    (state['bookmarks'] as List).isNotEmpty ||
    (state['mobileLibrary'] as Map).isNotEmpty ||
    (state['mobileMockHistory'] as List).isNotEmpty ||
    (state['mobileMockSummaries'] as Map).isNotEmpty ||
    state['mobileSession'] != null ||
    state['mobileMock'] != null;
