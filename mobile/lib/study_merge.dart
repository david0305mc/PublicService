import 'dart:convert';
import 'dart:math';

import 'study_state.dart';
import 'sync_items.dart' show maxDayPoints, dayBucket;

Map<String, dynamic> copyRecords(Map<String, dynamic> state) =>
    jsonDecode(jsonEncode(state)) as Map<String, dynamic>;

// Recovery snapshots are device-local and must never recursively nest or upload.
Map<String, dynamic> withoutRecovery(Map<String, dynamic> state) =>
    copyRecords(state)
      ..remove('mobileBeforeRestore')
      ..remove('mobileBeforeMerge')
      ..remove('mobileMergedGuest');

int _stamp(dynamic value) => value is int && value >= 0 ? value : 0;
String _signature(Map<String, dynamic> a) => jsonEncode([
  a['day'],
  a['questionId'],
  a['answer'],
  a['confidence'],
  a['correct'],
  a['mock'] == true,
]);

Map<String, dynamic> _review(
  Map<String, dynamic> a,
  Map<String, dynamic>? previous,
) {
  final stage =
      a['correct'] == true && a['confidence'] == 'sure' && previous != null
      ? min((previous['stage'] as int) + 1, 4)
      : 0;
  final date = DateTime.tryParse('${a['day']}T12:00:00');
  if (date == null) throw const FormatException('손상된 풀이 날짜입니다.');
  final next = date.add(Duration(days: [1, 3, 7, 14, 30][stage]));
  final due =
      '${next.year}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
  return {
    'stage': stage,
    'due': due,
    'correct': a['correct'],
    'confidence': a['confidence'],
    'wrongCount':
        (previous?['wrongCount'] ?? 0) + (a['correct'] == false ? 1 : 0),
    'count': ((previous?['count'] as int?) ?? 0) + 1,
    'lastStudied': a['day'],
  };
}

/// Input and output use the existing version-1 backup format. Neither input is
/// mutated. Active screens of [localRaw] are kept.
Map<String, dynamic> mergeStudyRecords(
  Map<String, dynamic> localRaw,
  Map<String, dynamic> remoteRaw,
) {
  final local = parseState(jsonEncode(localRaw));
  final remote = parseState(jsonEncode(remoteRaw));
  final editsA = local['edits'] as Map;
  final editsB = remote['edits'] as Map;
  final edits = <String, dynamic>{...editsB, ...editsA};
  for (final key in {...editsA.keys, ...editsB.keys}) {
    edits[key as String] = max(_stamp(editsA[key]), _stamp(editsB[key]));
  }
  final defaults = initialState()['settings'] as Map;
  final settings = <String, dynamic>{};
  for (final key in {
    ...defaults.keys,
    ...remote['settings'].keys,
    ...local['settings'].keys,
  }) {
    final a = local['settings'][key];
    final b = remote['settings'][key];
    final ta = _stamp(editsA['setting:$key']);
    final tb = _stamp(editsB['setting:$key']);
    settings[key as String] = ta != 0 || tb != 0
        ? (ta > tb ? a : b)
        : (b == null || b == defaults[key] ? a ?? b : b);
  }

  final library = <String, dynamic>{
    ...remote['mobileLibrary'] as Map<String, dynamic>,
  };
  for (final entry
      in (local['mobileLibrary'] as Map<String, dynamic>).entries) {
    if (library[entry.key] == null ||
        _stamp(entry.value['updatedAt']) >
            _stamp(library[entry.key]['updatedAt'])) {
      library[entry.key] = entry.value;
    }
  }
  final starsA = (local['bookmarks'] as List).cast<String>().toSet();
  final starsB = (remote['bookmarks'] as List).cast<String>().toSet();
  final starKeys = <String>{...starsA, ...starsB};
  for (final key in edits.keys.where((k) => k.startsWith('star:'))) {
    starKeys.add(key.substring(5));
  }
  final stars = starKeys.where((id) {
    final a = _stamp(editsA['star:$id']);
    final b = _stamp(editsB['star:$id']);
    if (a == 0 && b == 0) return starsA.contains(id) || starsB.contains(id);
    return a > b ? starsA.contains(id) : starsB.contains(id);
  }).toList()..sort();

  final events = <String, Map<String, dynamic>>{};
  for (final source in [remote, local]) {
    final groups = <String, String>{};
    final occurrences = <String, int>{};
    for (final row in source['attempts'] as List) {
      final a = Map<String, dynamic>.from(row as Map);
      a['dayBucket'] ??= groups.putIfAbsent(a['day'], () => dayBucket(a));
      final signature = _signature(a);
      final count = (occurrences[signature] ?? 0) + 1;
      occurrences[signature] = count;
      final id = a['id'] is String && (a['id'] as String).isNotEmpty
          ? a['id'] as String
          : 'legacy:${base64Url.encode(utf8.encode(signature))}:$count';
      final previous = events[id];
      if (previous != null && _signature(previous) != signature) {
        throw const FormatException('같은 풀이 ID의 내용이 다릅니다. 기존 기록을 유지합니다.');
      }
      events[id] = {...?previous, ...a, 'id': id};
    }
  }
  final attempts = events.values.toList()
    ..sort((a, b) {
      final byDay = (a['day'] as String).compareTo(b['day'] as String);
      if (byDay != 0) return byDay;
      final byTime = _stamp(a['at']).compareTo(_stamp(b['at']));
      return byTime != 0
          ? byTime
          : (a['id'] as String).compareTo(b['id'] as String);
    });
  final progress = <String, dynamic>{};
  for (final source in [remote, local]) {
    for (final entry in (source['progress'] as Map).entries) {
      final previous = progress[entry.key];
      if (previous == null ||
          (entry.value['lastStudied'] ?? '').toString().compareTo(
                (previous['lastStudied'] ?? '').toString(),
              ) >
              0 ||
          (entry.value['lastStudied'] == previous['lastStudied'] &&
              (entry.value['count'] as int) > (previous['count'] as int))) {
        progress[entry.key as String] = entry.value;
      }
    }
  }
  final rebuilt = <String, Map<String, dynamic>>{};
  for (final a in attempts) {
    final id = a['questionId'] as String;
    final previous = rebuilt[id];
    rebuilt[id] = _review(a, previous);
  }
  for (final entry in rebuilt.entries) {
    final old = progress[entry.key];
    // Keep summary-only history, but still apply known later answers.
    if (old == null || (old['count'] as int) <= (entry.value['count'] as int)) {
      if (old == null ||
          (old['lastStudied'] ?? '').toString().compareTo(
                entry.value['lastStudied'] as String,
              ) <=
              0) {
        progress[entry.key] = entry.value;
      }
    } else {
      var summary = Map<String, dynamic>.from(old as Map);
      final lastKnown = (old['lastStudied'] ?? '').toString();
      if (lastKnown.isNotEmpty) {
        for (final a in attempts.where(
          (a) =>
              a['questionId'] == entry.key &&
              (a['day'] as String).compareTo(lastKnown) > 0,
        )) {
          summary = _review(a, summary);
        }
      }
      progress[entry.key] = summary;
    }
  }

  final focus = <List<int>>[];
  for (final source in [remote, local]) {
    for (final row in source['focus'] as List) {
      if (row is List &&
          row.length == 2 &&
          row.every((n) => n is int && n >= 0) &&
          row[1] > row[0]) {
        focus.add(row.cast<int>().toList());
      }
    }
  }
  focus.sort((a, b) => a[0].compareTo(b[0]));
  final ranges = <List<int>>[];
  for (final range in focus) {
    if (ranges.isNotEmpty && range[0] <= ranges.last[1]) {
      ranges.last[1] = max(ranges.last[1], range[1]);
    } else {
      ranges.add(range);
    }
  }
  final spaces = <String, dynamic>{};
  for (final source in [remote, local]) {
    for (final entry in (source['studySpaces'] as Map).entries) {
      if (entry.value is! Map) throw const FormatException('손상된 학습 공간입니다.');
      final previous = spaces[entry.key];
      if (previous == null ||
          _stamp(entry.value['updatedAt']) > _stamp(previous['updatedAt'])) {
        spaces[entry.key as String] = entry.value;
      }
    }
  }
  final handoff = _stamp(local['handoffAt']) > _stamp(remote['handoffAt'])
      ? local
      : remote;
  final localMock = local['mock'];
  final remoteMock = remote['mock'];
  int finished(dynamic m) => m is Map && m['finished'] != null
      ? _stamp(m['finishedAt']) != 0
            ? _stamp(m['finishedAt'])
            : DateTime.tryParse(m['finished'].toString())
                      ?.millisecondsSinceEpoch ??
                  0
      : 0;
  final mock = localMock is Map && localMock['finished'] == null
      ? localMock
      : finished(localMock) > finished(remoteMock)
      ? localMock
      : remoteMock;
  final paperResults = <String, dynamic>{};
  for (final state in [remote, local]) {
    for (final entry
        in (state['mobilePaperResults'] as Map? ?? const {}).entries) {
      final previous = paperResults[entry.key];
      if (previous == null || entry.value['at'] >= previous['at']) {
        paperResults[entry.key as String] = entry.value;
      }
    }
  }
  final drives = <String, dynamic>{};
  for (final state in [remote, local]) {
    for (final entry
        in (state['mobileDrivingRuns'] as Map? ?? const {}).entries) {
      final old = drives[entry.key];
      final row = entry.value;
      if (old == null ||
          (old['finishedAt'] == null && row['finishedAt'] != null) ||
          (old['finishedAt'] == null &&
              row['finishedAt'] == null &&
              row['updatedAt'] >= old['updatedAt'])) {
        drives[entry.key as String] = row;
      }
    }
  }
  return parseState(
    jsonEncode({
      ...withoutRecovery(local),
      ...withoutRecovery(remote),
      'settings': settings,
      'attempts': attempts,
      'progress': progress,
      'bookmarks': stars,
      'edits': edits,
      'focus': ranges,
      'studySpaces': spaces,
      'session': local['session'],
      'mobileSession': local['mobileSession'],
      if (paperResults.isNotEmpty) 'mobilePaperResults': paperResults,
      if (drives.isNotEmpty) 'mobileDrivingRuns': drives,
      'mobileMock': local['mobileMock'],
      'mobileMockArchive': {
        for (final entry in [
          ...remote['mobileMockArchive'] as List,
          ...local['mobileMockArchive'] as List,
        ])
          entry['id']: entry,
      }.values.toList(),
      'mobileMockHistory': {
        for (final entry in [
          ...remote['mobileMockHistory'] as List,
          ...local['mobileMockHistory'] as List,
        ])
          entry['id']: entry,
      }.values.toList(),
      'mobileMockSummaries': {
        ...remote['mobileMockSummaries'] as Map,
        ...local['mobileMockSummaries'] as Map,
      },
      for (final field in ['mobileDays', 'mobileResume'])
        field: {...remote[field] as Map, ...local[field] as Map},
      'mobilePoints': {
        for (final day in {
          ...(remote['mobilePoints'] as Map).keys,
          ...(local['mobilePoints'] as Map).keys,
        })
          day: ({
            ...?remote['mobilePoints'][day] as List?,
            ...?local['mobilePoints'][day] as List?,
          }.toList()..sort()).take(maxDayPoints).toList(),
      },
      'mobileLibrary': library,
      'mobilePaperSessions': {
        ...remote['mobilePaperSessions'] as Map,
        ...local['mobilePaperSessions'] as Map,
      },
      'mock': mock,
      'handoff': handoff['handoff'],
      'handoffAt': handoff['handoffAt'],
    }),
  );
}
