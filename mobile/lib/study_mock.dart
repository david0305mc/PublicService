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
  bool get available => complete && questions.every((q) => q.key.isNotEmpty);
  bool get complete =>
      questions.length == expected &&
      questions.every((q) => !q.subjectReviewPending) &&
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
  for (final q in bank.questions.where((q) => q.hasPaper)) {
    final profile = q.data['profileId'];
    if (!q.technicalPractice &&
        ![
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
          title: first.technicalPractice
              ? '${first.practicePeriod} ${first.data['examName']}'
              : '${first.year}년 ${first.data['examName']} · 책형 ${first.data['booklet'] ?? '미표기'}',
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
    if (a.questions.first.technicalPractice &&
        b.questions.first.technicalPractice) {
      return a.id.compareTo(b.id);
    }
    return (b.questions.first.data['examDate'] as String? ?? '').compareTo(
      a.questions.first.data['examDate'] as String? ?? '',
    );
  });
  return List.unmodifiable([...result, ..._civilExams(bank)]);
}

enum MixWindow {
  all(0, '전체'),
  recent3(3, '최근 3개년'),
  recent5(5, '최근 5개년');

  const MixWindow(this.years, this.label);
  final int years;
  final String label;
}

enum MixFocus {
  even('고르게'),
  unseen('안 푼 문제 우선'),
  wrong('오답 우선');

  const MixFocus(this.label);
  final String label;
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
    _ when latest.questions.first.forecast =>
      latest.questions.first.data['examName'] as String,
    _ => latest.title.replaceFirst(RegExp(r'^\d+년 '), ''),
  };
  String get range {
    final start = papers.last.questions.first.year;
    final end = latest.questions.first.year;
    return '${start == end ? end : "$start~$end"}년 · ${papers.length}회분';
  }

  bool get history => isHannProfile(latest.profile);
  int origin(TimedExam paper) => history
      ? int.parse(
          (paper.questions.first.data['examId'] as String).split('-').last,
        )
      : paper.questions.first.year;
  Set<int> get origins => {for (final p in papers) origin(p)};
  String get selectedLabel => '${origins.join("·")}${history ? "회" : "년"}';

  MixedExam restrict(Set<int> sources) {
    if (sources.length < 2 || !origins.containsAll(sources)) {
      throw StateError('출제할 ${history ? "회차" : "연도"}를 두 개 이상 다시 골라 주세요.');
    }
    return MixedExam._(
      List.unmodifiable(papers.where((p) => sources.contains(origin(p)))),
    );
  }

  // A winter update may precede the first sitting of the new year.
  // Anchor to the latest complete sitting for this track and authority.
  MixedExam within(MixWindow window) {
    if (window == MixWindow.all) return this;
    final cutoff = latest.questions.first.year - window.years;
    return MixedExam._(
      List.unmodifiable(papers.where((p) => p.questions.first.year > cutoff)),
    );
  }

  /// Match each numbered slot of the latest selected sitting. A year with
  /// many papers should not dominate the draw merely because it is larger.
  List<Question> _historySlots(
    Random random,
    bool Function(Question) preferred,
  ) {
    if (!history) throw StateError('시대 구성은 한능검에서만 사용할 수 있습니다.');
    (String, int) slot(Question q) =>
        (q.data['unit'] as String, q.data['points'] as int);
    final available = <(String, int), List<Question>>{};
    for (final paper in papers) {
      for (final q in paper.questions) {
        if (q.mockEligible) (available[slot(q)] ??= []).add(q);
      }
    }
    final yearCounts = <int, int>{};
    final paperCounts = <String, int>{};
    final result = <Question>[];
    for (final model in latest.questions) {
      final rows = available[slot(model)];
      if (rows == null || rows.isEmpty) {
        throw StateError('시대와 배점에 맞는 문항이 부족해요. 회차를 추가해 주세요.');
      }
      final priority = rows.where(preferred).toList();
      final candidates = priority.isNotEmpty ? priority : rows;
      final years = <int, Map<String, List<Question>>>{};
      for (final q in candidates) {
        final key = q.data['examId'] as String;
        ((years[q.year] ??= {})[key] ??= []).add(q);
      }
      final year = _leastUsed(years.keys, yearCounts, random);
      final paper = _leastUsed(years[year]!.keys, paperCounts, random);
      final choices = years[year]![paper]!;
      final chosen = choices[random.nextInt(choices.length)];
      result.add(chosen);
      rows.remove(chosen);
    }
    return result;
  }

  T _leastUsed<T>(Iterable<T> keys, Map<T, int> counts, Random random) {
    final lowest = keys.map((k) => counts[k] ?? 0).reduce(min);
    final tied = keys.where((k) => (counts[k] ?? 0) == lowest).toList();
    final key = tied[random.nextInt(tied.length)];
    counts[key] = lowest + 1;
    return key;
  }

  /// Fill each subject and point quota with priority questions first.
  /// Within either tier rotate years (or papers in a single year).
  List<Question> draw({
    required Map<String, dynamic> progress,
    MixFocus focus = MixFocus.even,
    required Random random,
    bool matchEras = false,
  }) {
    if (papers.length < 2) throw StateError('선택한 기간에 회차가 부족합니다.');
    bool preferred(Question q) => switch (focus) {
      MixFocus.even => false,
      MixFocus.unseen => progress[q.id] == null,
      MixFocus.wrong => progress[q.id]?['correct'] == false,
    };
    if (matchEras) return _historySlots(random, preferred);
    final multipleYears =
        latest.questions.first.year != papers.last.questions.first.year;
    final result = <Question>[];
    for (final subject in latest.subjects) {
      final rows = <Question>[];
      final quotas = <int, int>{};
      final buckets = <(int, bool), Map<Object, List<Question>>>{};
      for (final p in papers) {
        for (final q in p.questions.where((q) => q.subject == subject)) {
          final points = isHannProfile(latest.profile)
              ? q.data['points'] as int
              : 1;
          if (p == latest) quotas[points] = (quotas[points] ?? 0) + 1;
          if (!q.mockEligible) continue;
          final group = multipleYears ? q.year : p.id;
          ((buckets[(points, preferred(q))] ??= {})[group] ??= []).add(q);
        }
      }
      for (final entry in quotas.entries) {
        var left = entry.value;
        for (final tier in [true, false]) {
          if (left == 0) break;
          final groups = buckets[(entry.key, tier)]?.values.toList() ?? [];
          groups.shuffle(random);
          for (final group in groups) {
            group.shuffle(random);
          }
          while (left > 0 && groups.isNotEmpty) {
            for (final group in groups) {
              rows.add(group.removeLast());
              if (--left == 0) break;
            }
            groups.removeWhere((g) => g.isEmpty);
          }
        }
        if (left > 0) throw StateError('배점에 맞는 문항이 부족합니다.');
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
  /// Compare local full results only. Summaries have no subject breakdown.
  /// Keep levels, authorities, time limits and random settings separate.
  Map? previousMock(Map result) {
    final paper = result['paperId'];
    if (paper is! String || result['finishedAt'] is! int) return null;
    final profile = result['profile'];
    final mixed = paper.startsWith('mixed::');
    final subjects = (result['subjects'] as Map).keys.toSet();
    Map? best;
    for (final row in mockHistory.cast<Map>()) {
      if (row['id'] == result['id'] ||
          row['finishedAt'] >= result['finishedAt'] ||
          row['profile'] != profile ||
          row['durationMs'] != result['durationMs'] ||
          !setEquals((row['subjects'] as Map).keys.toSet(), subjects)) {
        continue;
      }
      final other = row['paperId'] as String;
      if (mixed || other.startsWith('mixed::') || !isHannProfile(profile)) {
        if (paper != other) continue;
      }
      if (best == null || row['finishedAt'] > best['finishedAt']) best = row;
    }
    return best;
  }

  List<Question> mockMisses(Map result, {String? unit, String? subject}) => [
    for (final id in result['ids'] as List)
      if (result['results'][id]['correct'] == false)
        if (bank.byId[id] case final q?)
          if ((unit == null || unit == q.data['unit']) &&
              (subject == null || subject == q.subject) &&
              q.revision == result['revisions'][id] &&
              !q.autoCredit &&
              q.key.isNotEmpty)
            q,
  ];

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
      if (!p.complete) continue;
      // Keep foundation exercises out of the annual forecast pool.
      if (p.questions.first.technicalPractice && !p.questions.first.forecast) {
        continue;
      }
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

  Future<void> startMixedMock(
    MixedExam exam, {
    MixWindow window = MixWindow.all,
    MixFocus focus = MixFocus.even,
    Set<int>? sources,
    bool matchEras = false,
  }) async {
    final pool = mixedExams.where((e) => e.id == exam.id).firstOrNull;
    if (pool == null) throw StateError('시험 설정을 다시 확인해 주세요.');
    final selected = sources == null
        ? pool.within(window)
        : pool.restrict(sources);
    await _startTimed(
      selected.latest,
      selected.draw(
        progress: progress,
        focus: focus,
        random: Random(),
        matchEras: matchEras,
      ),
      matchEras: matchEras,
      mixed: selected,
      manual: sources != null,
      window: window,
      focus: focus,
    );
  }

  // Keep the original slot, subject, awarding authority and weight. Never
  // use a second copy of an ID, even across overlapping civil-service tracks.
  List<Question>? fixedDraw(TimedExam paper) {
    if (!paper.complete) return null;
    final exclude = statusEnabled(StatusOption.exclude);
    bool replace(Question q) => q.key.isEmpty || (exclude && !q.mockEligible);
    if (!paper.questions.any(replace)) return paper.questions;
    final used = paper.questions.map((q) => q.id).toSet();
    final result = <Question>[];
    for (final slot in paper.questions) {
      if (!replace(slot)) {
        result.add(slot);
        continue;
      }
      final candidates = bank.timedExams
          .where(
            (e) =>
                e.profile == paper.profile &&
                e.trackId == paper.trackId &&
                e.complete &&
                e.questions.first.data['examType'] == slot.data['examType'],
          )
          .expand((e) => e.questions)
          .where(
            (q) =>
                q.subject == slot.subject &&
                q.mockEligible &&
                !used.contains(q.id) &&
                q.data['points'] == slot.data['points'] &&
                (!isHannProfile(paper.profile) ||
                    q.data['unit'] == slot.data['unit']),
          )
          .toList();
      if (candidates.isEmpty) return null;
      final chosen = candidates.first;
      result.add(chosen);
      used.add(chosen.id);
    }
    return result;
  }

  Future<void> startMock(TimedExam paper, {DateTime? now}) async {
    final actual = bank.timedExams
        .expand((p) => [p, ?p.withoutHistory])
        .where((p) => p.id == paper.id)
        .firstOrNull;
    if (actual == null || !actual.complete) {
      throw StateError('모의고사 수록 상태를 확인해 주세요.');
    }
    final draw = fixedDraw(actual);
    if (draw == null) throw StateError('같은 과목과 배점의 대체 문항이 부족합니다.');
    await _startTimed(actual, draw, now: now);
  }

  Future<void> _startTimed(
    TimedExam actual,
    List<Question> questions, {
    DateTime? now,
    MixedExam? mixed,
    bool manual = false,
    bool matchEras = false,
    MixWindow window = MixWindow.all,
    MixFocus focus = MixFocus.even,
  }) => change((s) {
    if (s['mobileMock'] != null) throw StateError('진행 중인 모의고사를 마쳐 주세요.');
    if (mockHistory.length >= 5000) throw StateError('모의고사 이력 용량을 확인해 주세요.');
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final custom =
        mixed != null && (window != MixWindow.all || focus != MixFocus.even);
    if (questions.length != actual.expected ||
        questions.map((q) => q.id).toSet().length != questions.length ||
        questions.any(
          (q) =>
              q.key.isEmpty ||
              ((mixed != null || statusEnabled(StatusOption.exclude)) &&
                  !q.mockEligible),
        )) {
      throw StateError('중복 없이 출제할 수 있는 문항이 부족합니다.');
    }
    final filled = mixed == null && !identical(questions, actual.questions);
    final source = filled
        ? '${actual.id}::filled'
        : manual && mixed != null
        ? '${mixed.id}::pick::${mixed.origins.join("-")}::${focus.name}'
        : custom
        ? '${mixed.id}::${window.name}::${focus.name}'
        : mixed?.id ?? actual.id;
    final title = mixed == null
        ? (filled ? "${actual.title} · 대체 출제" : actual.title)
        : manual || custom
        ? '랜덤 · ${mixed.name} · ${manual ? mixed.selectedLabel : window.label} · ${focus.label}'
        : '랜덤 · ${mixed.name}';
    s['mobileMock'] = {
      'id': 'timed-$at-${Random.secure().nextInt(1 << 32)}',
      'paperId': matchEras ? '$source::eras' : source,
      'title': matchEras
          ? '$title · ${mixed!.origin(mixed.latest)}회 시대 구성'
          : title,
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
        // Keep the official result, without inventing a practice attempt.
        if (!q.canPractice) continue;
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
        'thresholdMet':
            isHannProfile(m['profile']) ||
                m['profile'] == 'electrical-craftsman-written'
            ? score >= 60
            : m['profile'] == civilMockProfile
            ? subjects.values.every((v) => v['score'] >= 40)
            : score >= 60 && subjects.values.every((v) => v['score'] >= 40),
      });
      s['mobileMock'] = null;
    });
  }
}
