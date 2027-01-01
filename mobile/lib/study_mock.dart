part of 'study.dart';

class TimedExam {
  TimedExam({
    required this.id,
    required this.title,
    required this.profile,
    required this.minutes,
    required this.expected,
    required this.subjects,
    required this.questions,
    this.trackId,
  });
  final String id, title, profile;

  /// Set for 9급 exams, which share their common subjects between tracks.
  final String? trackId;
  final int minutes, expected;
  final List<String> subjects;
  final List<Question> questions;
  bool get available =>
      questions.length == expected &&
      questions.every((q) => q.key.isNotEmpty && !q.subjectReviewPending) &&
      subjects.every((s) {
        final rows = questions.where((q) => q.subject == s).toList();
        final count = expected ~/ subjects.length;
        final numbers = rows
            .map((q) => q.data['subjectNumber'] ?? q.data['number'])
            .toSet();
        return rows.length == count &&
            numbers.length == count &&
            List.generate(count, (i) => i + 1).every(numbers.contains);
      });

  /// From 2027 the 9급 exam replaces its Korean history paper with a separate
  /// certificate. Null when this exam has no history paper to leave out.
  TimedExam? get withoutHistory {
    if (trackId == null || !subjects.contains('history')) return null;
    final perSubject = expected ~/ subjects.length;
    return TimedExam(
      id: '$id::no-history',
      title: '$title · 한국사 제외',
      profile: profile,
      minutes: minutes - perSubject,
      expected: expected - perSubject,
      subjects: [...subjects.where((s) => s != 'history')],
      questions: List.unmodifiable(
        questions.where((q) => q.subject != 'history'),
      ),
      trackId: trackId,
    );
  }
}

/// A track lists every subject it can meet; each exam body sets its own four.
const _otherBodySubject = {
  'tax-9': {'national': 'localtax', 'local': 'tax'},
};

/// Each year's 9급 exam as one track sat it: Korean, English, Korean history
/// and the track's two major subjects.
List<TimedExam> _civilExams(QuestionBank bank) {
  final papers = <String, Map<String, StudyPaper>>{};
  for (final p in bank.papers) {
    if (p.source != 'national' && p.source != 'local') continue;
    if (!p.examName.contains(' 9급')) continue;
    ((papers['${p.year}::${p.examName}'] ??= {}))[p.subject] ??= p;
  }
  final result = <TimedExam>[];
  for (final track in bank.tracks.where((t) => t['grade'] == '9급')) {
    for (final entry in papers.entries) {
      final first = entry.value.values.first;
      if (!examSourcesOf(track).contains(first.source)) continue;
      final minutes = (bank.examRules['mockPaperRules'] as List?)
          ?.where(
            (r) =>
                first.year >= (r['fromYear'] ?? 0) &&
                first.year <= (r['throughYear'] ?? 9999),
          )
          .firstOrNull?['minutes'];
      if (minutes is! int) continue;
      final listed = examSubjectsOf(track)
        ..remove(_otherBodySubject[track['id']]?[first.source]);
      const common = ['korean', 'english', 'history'];
      final subjects = [...common, ...listed.where((s) => !common.contains(s))];
      if (subjects.length != 5 || !subjects.every(entry.value.containsKey)) {
        continue;
      }
      result.add(
        TimedExam(
          id: 'civil::${track['id']}::${entry.key}',
          title: '${first.year}년 ${first.examName} ${track['name']}',
          profile: civilMockProfile,
          minutes: minutes,
          expected: 100,
          subjects: subjects,
          questions: List.unmodifiable([
            for (final s in subjects) ...entry.value[s]!.questions,
          ]),
          trackId: track['id'] as String,
        ),
      );
    }
  }
  return result..sort((a, b) {
    final year = b.questions.first.year.compareTo(a.questions.first.year);
    return year != 0 ? year : a.id.compareTo(b.id);
  });
}

List<TimedExam> buildTimedExams(QuestionBank bank) {
  final groups = <String, List<Question>>{};
  for (final q in bank.questions.where((q) => q.official)) {
    final profile = q.data['profileId'];
    if (![
      'realtor-stage1',
      'realtor-stage2',
      'hann-advanced',
      'hann-basic',
    ].contains(profile)) {
      continue;
    }
    final key = '${q.data['examId']}::${q.data['booklet'] ?? ''}::$profile';
    (groups[key] ??= []).add(q);
  }
  final result = <TimedExam>[];
  for (final entry in groups.entries) {
    final first = entry.value.first;
    final profile = first.data['profileId'] as String;
    final rules = bank.examRules['profiles']?[profile] as Map?;
    if (rules == null) continue;
    final track = bank.tracks
        .where((t) => t['profileId'] == profile)
        .firstOrNull;
    if (track == null) continue;
    final sessions =
        (rules['sessions'] as List?) ??
        [
          {
            'session': 1,
            'subjectIds': track['subjectIds'],
            'minutes': rules['minutes'],
            'questions':
                (rules['questionsPerSubject'] as int) *
                (track['subjectIds'] as List).length,
          },
        ];
    for (final rule in sessions) {
      final subjects = (rule['subjectIds'] as List).cast<String>();
      final rows =
          entry.value.where((q) => subjects.contains(q.subject)).toList()
            ..sort((a, b) {
              final subject = subjects
                  .indexOf(a.subject)
                  .compareTo(subjects.indexOf(b.subject));
              return subject != 0
                  ? subject
                  : (a.data['number'] as int).compareTo(
                      b.data['number'] as int,
                    );
            });
      if (rows.isEmpty) continue;
      result.add(
        TimedExam(
          id: '${entry.key}::${rule['session']}',
          title:
              '${first.year}년 ${first.data['examName']} · 책형 ${first.data['booklet'] ?? '미표기'}',
          profile: profile,
          minutes: rule['minutes'] as int,
          expected: rule['questions'] as int,
          subjects: subjects,
          questions: List.unmodifiable(rows),
        ),
      );
    }
  }
  result.sort((a, b) {
    final year = b.questions.first.year.compareTo(a.questions.first.year);
    if (year != 0) return year;
    return (b.questions.first.data['examDate'] as String? ?? '').compareTo(
      a.questions.first.data['examDate'] as String? ?? '',
    );
  });
  return List.unmodifiable([...result, ..._civilExams(bank)]);
}

/// Complete sittings with the same subjects, track and exam authority.
class MixedExam {
  MixedExam._(this.papers);
  final List<TimedExam> papers;
  TimedExam get latest => papers.first;
  String get id => 'mixed::${latest.id}';
  String get name => switch (latest.profile) {
    'hann-advanced' => '한능검 심화',
    'hann-basic' => '한능검 기본',
    'realtor-stage1' => '공인중개사 1차',
    'realtor-stage2' => '공인중개사 2차 ${latest.expected == 80 ? 1 : 2}교시',
    _ => latest.title.replaceFirst(RegExp(r'^\d+년 '), ''),
  };
  String get range {
    final start = papers.last.questions.first.year;
    final end = latest.questions.first.year;
    return '${start == end ? end : "$start~$end"}년 · ${papers.length}회분';
  }

  // Match the latest sitting's subject and point distribution. Draw in
  // rounds so that a year with more sittings does not dominate the sample.
  List<Question> _draw(Random random) {
    final multipleYears =
        latest.questions.first.year != papers.last.questions.first.year;
    final result = <Question>[];
    for (final subject in latest.subjects) {
      final rows = <Question>[];
      final quotas = <int, int>{};
      final buckets = <int, Map<Object, List<Question>>>{};
      for (final p in papers) {
        for (final q in p.questions.where((q) => q.subject == subject)) {
          final points = isHannProfile(latest.profile)
              ? q.data['points'] as int
              : 1;
          if (p == latest) quotas[points] = (quotas[points] ?? 0) + 1;
          // A corrected question that awards points even when left blank
          // belongs on its historical paper only.
          if (q.autoCredit == true) continue;
          final group = multipleYears ? q.year : p.id;
          ((buckets[points] ??= {})[group] ??= []).add(q);
        }
      }
      for (final entry in quotas.entries) {
        final groups = buckets[entry.key]?.values.toList() ?? [];
        if (groups.fold<int>(0, (n, g) => n + g.length) < entry.value) {
          throw StateError('배점에 맞는 문항이 부족합니다.');
        }
        groups.shuffle(random);
        for (final group in groups) {
          group.shuffle(random);
        }
        var left = entry.value;
        while (left > 0) {
          for (final group in groups) {
            if (group.isEmpty) continue;
            rows.add(group.removeLast());
            if (--left == 0) break;
          }
        }
      }
      result.addAll(rows..shuffle(random));
    }
    return result;
  }
}

int mockRemaining(Map mock, DateTime now) {
  final remaining = mock['remainingMs'] as int;
  final since = mock['runningSince'] as int?;
  return max(
    0,
    remaining -
        (since == null ? 0 : max(0, now.millisecondsSinceEpoch - since)),
  );
}

extension TimedStudy on StudyController {
  /// The common subjects belong to every 9급 track, so the track decides.
  bool isMyMock(TimedExam m) =>
      matchesMyExam(m.questions.first) &&
      (m.trackId == null || hasExam && m.trackId == examTrack!['id']);

  /// Mock exams to offer: my category, but only my own track of the 9급 exams.
  /// Those of the exam body I chose come first.
  List<TimedExam> get offeredMocks {
    final offered = bank.timedExams.where(
      (m) => m.trackId == null
          ? inExamScope(m.questions.first, ExamScope.category)
          : hasExam && m.trackId == examTrack!['id'],
    );
    return [...offered.where(isMyMock), ...offered.where((m) => !isMyMock(m))];
  }

  bool get skipsHistory => state['settings']['historyCertified'] == true;
  Future<void> setSkipsHistory(bool value) => change((s) {
    s['settings']['historyCertified'] = value;
    s['edits']['setting:historyCertified'] =
        DateTime.now().millisecondsSinceEpoch;
  });

  Map<String, dynamic>? get activeMock =>
      state['mobileMock'] as Map<String, dynamic>?;
  List<dynamic> get mockHistory => state['mobileMockHistory'] as List;

  /// Scores of exams finished on another phone, newest first.
  List<Map<String, dynamic>> get mockSummaries {
    final here = {for (final m in mockHistory) m['id']};
    return [
      for (final e in (state['mobileMockSummaries'] as Map).entries)
        if (!here.contains(e.key)) (e.value as Map).cast<String, dynamic>(),
    ]..sort(
      (a, b) => (b['finishedAt'] as int).compareTo(a['finishedAt'] as int),
    );
  }

  Future<void> archiveMock() => change((s) {
    final m = s['mobileMock'];
    if (m == null) return;
    if ((s['mobileMockArchive'] as List).length >= 5000) {
      throw StateError('보관함 용량을 확인해 주세요.');
    }
    (s['mobileMockArchive'] as List).add({
      ...m,
      'remainingMs': mockRemaining(m, DateTime.now()),
      'runningSince': null,
      'archivedAt': DateTime.now().millisecondsSinceEpoch,
    });
    s['mobileMock'] = null;
  });
  bool get validMock =>
      activeMock != null &&
      (activeMock!['ids'] as List).every(
        (id) =>
            bank.byId[id] != null &&
            activeMock!['revisions'][id] == bank.byId[id]!.revision,
      );

  List<MixedExam> get mixedExams {
    final groups = <String, List<TimedExam>>{};
    for (final original in offeredMocks) {
      final p = skipsHistory ? original.withoutHistory ?? original : original;
      if (!p.available) continue;
      final key =
          '${p.profile}:${p.trackId}:${p.questions.first.data['examType']}:${p.subjects.join(",")}';
      (groups[key] ??= []).add(p);
    }
    return [
      for (final papers in groups.values)
        if (papers.first.questions.first.year !=
                papers.last.questions.first.year ||
            isHannProfile(papers.first.profile) && papers.length > 1)
          MixedExam._(List.unmodifiable(papers)),
    ];
  }

  Future<void> startMixedMock(MixedExam exam) async {
    final pool = mixedExams.where((e) => e.id == exam.id).firstOrNull;
    if (pool == null) throw StateError('시험 설정을 다시 확인해 주세요.');
    await _startTimed(pool.latest, pool._draw(Random()), mixed: pool);
  }

  Future<void> startMock(TimedExam paper, {DateTime? now}) async {
    final actual = bank.timedExams
        .expand((p) => [p, ?p.withoutHistory])
        .where((p) => p.id == paper.id)
        .firstOrNull;
    if (actual == null || !actual.available) {
      throw StateError('모의고사 수록 상태를 확인해 주세요.');
    }
    await _startTimed(actual, actual.questions, now: now);
  }

  Future<void> _startTimed(
    TimedExam actual,
    List<Question> questions, {
    DateTime? now,
    MixedExam? mixed,
  }) => change((s) {
    if (s['mobileMock'] != null) throw StateError('진행 중인 모의고사를 마쳐 주세요.');
    if (mockHistory.length >= 5000) throw StateError('모의고사 이력 용량을 확인해 주세요.');
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    s['mobileMock'] = {
      'id': 'timed-$at-${Random.secure().nextInt(1 << 32)}',
      'paperId': mixed?.id ?? actual.id,
      'title': mixed == null ? actual.title : '랜덤 · ${mixed.name}',
      'profile': actual.profile,
      'ids': questions.map((q) => q.id).toList(),
      'revisions': {for (final q in questions) q.id: q.revision},
      'index': 0,
      'answers': <String, dynamic>{},
      'flags': <String>[],
      'durationMs': actual.minutes * 60000,
      'remainingMs': actual.minutes * 60000,
      'runningSince': at,
      'startedAt': at,
      'updatedAt': at,
    };
  }, needs: questions);

  Future<void> chooseMockAnswer(int? selected, {DateTime? now}) async {
    final time = now ?? DateTime.now();
    if (await finishExpiredMock(now: time)) return;
    await change((s) {
      final m = s['mobileMock'];
      if (!validMock || m['runningSince'] == null) {
        throw StateError('모의고사를 재개해 주세요.');
      }
      final q = bank.byId[m['ids'][m['index']]]!;
      if (selected != null && (selected < 0 || selected >= q.options.length)) {
        throw const FormatException('잘못된 답안입니다.');
      }
      if (selected == null) {
        m['answers'].remove(q.id);
      } else {
        m['answers'][q.id] = selected;
      }
      m['updatedAt'] = time.millisecondsSinceEpoch;
    });
  }

  Future<void> moveMock(int index) => change((s) {
    final m = s['mobileMock'];
    if (!validMock || index < 0 || index >= m['ids'].length) {
      throw StateError('문항을 확인해 주세요.');
    }
    m['index'] = index;
  });

  Future<void> flagMock() => change((s) {
    if (!validMock) throw StateError('문항 자료를 확인해 주세요.');
    final m = s['mobileMock'];
    final id = m['ids'][m['index']];
    final flags = m['flags'] as List;
    flags.contains(id) ? flags.remove(id) : flags.add(id);
  });

  Future<void> pauseMock({DateTime? now}) async {
    final time = now ?? DateTime.now();
    if (await finishExpiredMock(now: time)) return;
    if (activeMock == null || activeMock!['runningSince'] == null) return;
    await change((s) {
      final m = s['mobileMock'];
      m['remainingMs'] = mockRemaining(m, time);
      m['runningSince'] = null;
      m['updatedAt'] = time.millisecondsSinceEpoch;
    });
  }

  Future<void> resumeMock({DateTime? now}) => change((s) {
    if (!validMock) throw StateError('문항 자료가 변경되었습니다.');
    final m = s['mobileMock'];
    m['runningSince'] ??= (now ?? DateTime.now()).millisecondsSinceEpoch;
  });

  Future<bool> finishExpiredMock({DateTime? now}) async {
    final time = now ?? DateTime.now();
    if (activeMock == null ||
        !validMock ||
        mockRemaining(activeMock!, time) > 0) {
      return false;
    }
    await finishMock(now: time);
    return true;
  }

  Future<void> finishMock({DateTime? now}) async {
    if (activeMock == null) return;
    final time = now ?? DateTime.now();
    await change((s) {
      if (!validMock) throw StateError('문항 자료가 변경되어 자동 채점할 수 없습니다.');
      final m = s['mobileMock'];
      final stamp = time.millisecondsSinceEpoch;
      // A backup may contain this running draft and a completed copy from
      // another device. Preserve the draft without grading the same run twice.
      if ((s['mobileMockHistory'] as List).any((r) => r['id'] == m['id'])) {
        if ((s['mobileMockArchive'] as List).length >= 5000) {
          throw StateError('보관함 용량을 확인해 주세요.');
        }
        (s['mobileMockArchive'] as List).add({
          ...m,
          'remainingMs': mockRemaining(m, time),
          'runningSince': null,
          'archivedAt': stamp,
        });
        s['mobileMock'] = null;
        return;
      }
      if ((s['mobileMockHistory'] as List).length >= 5000) {
        throw StateError('모의고사 이력 용량을 확인해 주세요.');
      }
      final answers = <String, dynamic>{};
      final subjects = <String, dynamic>{};
      for (final id in m['ids']) {
        final q = bank.byId[id]!;
        final selected = m['answers'][id] as int?;
        final correct = q.autoCredit == true || q.key.contains(selected);
        final result = {
          'questionId': id,
          'answer': selected,
          'correct': correct,
          'key': q.key,
          'subject': q.subject,
          'points': q.data['points'] ?? 1,
        };
        answers[id] = result;
        final bucket = subjects.putIfAbsent(
          q.subject,
          () => <String, dynamic>{
            'total': 0,
            'correct': 0,
            'points': 0,
            'maxPoints': 0,
          },
        );
        bucket['total']++;
        if (correct) bucket['correct']++;
        bucket['maxPoints'] += q.data['points'] as int? ?? 1;
        if (correct) bucket['points'] += q.data['points'] as int? ?? 1;
        final due = dayKey(DateTime(time.year, time.month, time.day + 1));
        final attempt = {
          'id': '${m['id']}::$id',
          'at': stamp,
          'questionId': id,
          'answer': selected,
          'correct': correct,
          'confidence': selected == null ? 'unknown' : 'unsure',
          'day': dayKey(time),
          'due': due,
          'mock': true,
          'gradingRevision': q.revision,
          'contentRevision': q.data['contentRevision'] ?? 1,
        };
        (s['attempts'] as List).add(attempt);
        s['progress'][id] = {
          'stage': 0,
          'due': due,
          'correct': correct,
          'confidence': attempt['confidence'],
          'wrongCount':
              (s['progress'][id]?['wrongCount'] ?? 0) + (correct ? 0 : 1),
          'count': ((s['progress'][id]?['count'] as int?) ?? 0) + 1,
          'lastStudied': dayKey(time),
        };
      }
      for (final bucket in subjects.values) {
        bucket['score'] = isHannProfile(m['profile'])
            ? (bucket['points'] as int).toDouble()
            : bucket['correct'] * 100 / bucket['total'];
      }
      final score =
          subjects.values
              .map((v) => v['score'] as double)
              .reduce((a, b) => a + b) /
          subjects.length;
      (s['mobileMockHistory'] as List).add({
        ...m,
        'finishedAt': stamp,
        'expired': mockRemaining(m, time) == 0,
        'remainingMs': mockRemaining(m, time),
        'runningSince': null,
        'results': answers,
        'subjects': subjects,
        'score': score,
        'thresholdMet': isHannProfile(m['profile'])
            ? score >= 60
            : m['profile'] == civilMockProfile
            ? subjects.values.every((v) => v['score'] >= 40)
            : score >= 60 && subjects.values.every((v) => v['score'] >= 40),
      });
      s['mobileMock'] = null;
    });
  }
}
