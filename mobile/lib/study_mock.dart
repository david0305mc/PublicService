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
  });
  final String id, title, profile;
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
}

List<TimedExam> buildTimedExams(QuestionBank bank) {
  final groups = <String, List<Question>>{};
  for (final q in bank.questions.where((q) => q.official)) {
    final profile = q.data['profileId'];
    if (![
      'realtor-stage1',
      'realtor-stage2',
      'hann-advanced',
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
  result.sort(
    (a, b) => b.questions.first.year.compareTo(a.questions.first.year),
  );
  return List.unmodifiable(result);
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

  Future<void> startMock(TimedExam paper, {DateTime? now}) => change((s) {
    final actual = buildTimedExams(bank)
        .where((p) => p.id == paper.id)
        .firstOrNull;
    if (activeMock != null || actual == null || !actual.available) {
      throw StateError('진행 중인 모의고사를 마치거나 수록 상태를 확인해 주세요.');
    }
    if (mockHistory.length >= 5000) throw StateError('모의고사 이력 용량을 확인해 주세요.');
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    s['mobileMock'] = {
      'id': 'timed-$at-${Random.secure().nextInt(1 << 32)}',
      'paperId': actual.id,
      'title': actual.title,
      'profile': actual.profile,
      'ids': actual.questions.map((q) => q.id).toList(),
      'revisions': {for (final q in actual.questions) q.id: q.revision},
      'index': 0,
      'answers': <String, dynamic>{},
      'flags': <String>[],
      'durationMs': actual.minutes * 60000,
      'remainingMs': actual.minutes * 60000,
      'runningSince': at,
      'startedAt': at,
      'updatedAt': at,
    };
  }, needs: paper.questions);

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
        final correct = q.key.contains(selected);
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
          'count': ((s['progress'][id]?['count'] as int?) ?? 0) + 1,
          'lastStudied': dayKey(time),
        };
      }
      for (final bucket in subjects.values) {
        bucket['score'] = m['profile'] == 'hann-advanced'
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
        'thresholdMet': m['profile'] == 'hann-advanced'
            ? score >= 60
            : score >= 60 && subjects.values.every((v) => v['score'] >= 40),
      });
      s['mobileMock'] = null;
    });
  }
}
