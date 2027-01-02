part of 'study.dart';

/// The first choice in the exam picker. Add a category with its first content.
enum ExamCategory {
  civil('공무원'),
  certificate('자격증');

  const ExamCategory(this.label);
  final String label;
}

const technicalPrograms = {
  'industrial-safety',
  'electrical-engineer',
  'electrical-craftsman',
};
bool isTechnicalProgram(Object? id) => technicalPrograms.contains(id);

/// Every program in the bank needs an entry here; a test enforces it.
final _programCategories = {
  'civil-service': ExamCategory.civil,
  'hann': ExamCategory.certificate,
  'realtor': ExamCategory.certificate,
  'driving': ExamCategory.certificate,
  for (final id in technicalPrograms) id: ExamCategory.certificate,
};

/// Content without a program is civil-service content.
ExamCategory? examCategoryOf(Map<String, dynamic> trackOrQuestion) =>
    _programCategories[trackOrQuestion['programId'] ?? 'civil-service'];

/// How much of the bank a screen shows.
enum ExamScope { mine, category, all }

typedef ExamSelection = ({String trackId, List<String> sources});

const maxRecentExams = 4;

List<String> examSourcesOf(Map<String, dynamic> track) =>
    track['source'] is String
    ? [track['source'] as String]
    : const ['national', 'local'];

/// Realtor stages read better after the exam name.
String examTitleOf(Map<String, dynamic> track) =>
    track['programId'] == 'realtor'
    ? '${track['name']} ${track['grade']}'
    : '${track['grade']} ${track['name']}';

Set<String> examSubjectsOf(Map<String, dynamic> track) => {
  ...(track['subjectIds'] as List).cast<String>(),
  if (track['grade'] == '9급') 'history',
};

/// Reads saved recent exams, dropping only the entries that are malformed.
List<ExamSelection> _savedRecentExams(Object? raw) => [
  if (raw is List)
    for (final entry in raw)
      if (entry is Map &&
          entry['trackId'] is String &&
          entry['sources'] is List &&
          (entry['sources'] as List).every((s) => s is String))
        (
          trackId: entry['trackId'] as String,
          sources: (entry['sources'] as List).cast<String>().toList(),
        ),
];

List<ExamSelection> _latestExams(Iterable<ExamSelection> exams) {
  final seen = <String>{};
  return exams.where((e) => seen.add(e.trackId)).take(maxRecentExams).toList();
}

class StudyPaper {
  StudyPaper(this.id, this.questions, this.subjectName);
  final String id;
  final List<Question> questions;
  final String subjectName;
  Question get first => questions.first;
  int get year => first.year;
  String get subject => first.subject;
  String get source => first.data['examType'] as String? ?? '';
  String get program => first.data['programId'] as String? ?? 'civil-service';
  String get examName => first.data['examName'] as String? ?? '공식 기출';
  String get booklet => first.data['booklet'] as String? ?? '미표기';
  bool get partiallyReviewed => questions.any((q) => q.reviewPending);
  String get coverageLabel => partiallyReviewed
      ? '${questions.length}문항 일부 수록 · 나머지 검토 중'
      : '${questions.length}문항 수록';
  String get title => first.technicalPractice
      ? '${first.practicePeriod} $examName · $subjectName'
      : '$year년 $examName $subjectName';

  /// The library card shows only the cover, so this, the subject, year and
  /// [cardLabel] together must tell every paper apart.
  String get coverTitle => source == 'hann'
      ? '$_round\n한능검'
      : examName.replaceFirst(RegExp(r'^제\d+회 '), '').replaceFirst(' ', '\n');
  String get _round => RegExp(r'^제\d+회').stringMatch(examName) ?? '';

  /// What the cover does not say: round, amount and booklet.
  String get cardLabel => [
    if (source != 'hann' && _round.isNotEmpty) _round,
    '${questions.length}문항${partiallyReviewed ? '(일부)' : ''}',
    if (source != 'hann' && booklet != '미표기') '$booklet책형',
  ].join(' · ');
}

List<StudyPaper> buildStudyPapers(QuestionBank bank) {
  final groups = <String, List<Question>>{};
  for (final q in bank.questions.where((q) => q.hasPaper)) {
    final id =
        '${q.data['examId']}::${q.subject}::${Uri.encodeComponent(q.data['booklet'] as String? ?? '')}';
    (groups[id] ??= []).add(q);
  }
  final result = groups.entries.map((entry) {
    entry.value.sort(
      (a, b) => ((a.data['number'] as int?) ?? 0).compareTo(
        (b.data['number'] as int?) ?? 0,
      ),
    );
    return StudyPaper(
      entry.key,
      List.unmodifiable(entry.value),
      bank.subjectName(entry.value.first.subject),
    );
  }).toList();
  result.sort((a, b) {
    final year = b.year.compareTo(a.year);
    return year != 0 ? year : a.title.compareTo(b.title);
  });
  return List.unmodifiable(result);
}

void archivePaperSession(Map<String, dynamic> state) {
  final current = state['mobileSession'];
  if (current is Map && current['paperId'] is String) {
    (state['mobilePaperSessions'] as Map)[current['paperId']] = jsonDecode(
      jsonEncode(current),
    );
  }
}

extension LibraryStudy on StudyController {
  bool get examConfigured => state['settings']['mobileExamConfigured'] == true;
  Map<String, dynamic>? get examTrack {
    final id = state['settings']['trackId'];
    for (final track in bank.tracks) {
      if (track['id'] == id) return track;
    }
    return null;
  }

  String get examTitle => !examConfigured || examTrack == null
      ? '내 시험 설정'
      : examTitleOf(examTrack!);
  Set<String> get examSubjects =>
      examTrack == null ? const {} : examSubjectsOf(examTrack!);

  /// First launch, or an earlier version's user who never chose an exam.
  bool get needsExamIntro =>
      !examConfigured &&
      bank.tracks.isNotEmpty &&
      state['settings']['mobileExamIntroSeen'] != true;
  Future<void> skipExamIntro() => change((s) {
    s['settings']['mobileExamIntroSeen'] = true;
    s['edits']['setting:mobileExamIntroSeen'] =
        DateTime.now().millisecondsSinceEpoch;
  });

  List<StudyPaper> papersFor(Map<String, dynamic> track, List<String> sources) {
    final subjects = examSubjectsOf(track);
    return bank.papers
        .where(
          (p) => subjects.contains(p.subject) && sources.contains(p.source),
        )
        .toList();
  }

  Set<String> missingSubjects(Map<String, dynamic> track) =>
      examSubjectsOf(track).difference(
        papersFor(track, examSourcesOf(track)).map((p) => p.subject).toSet(),
      );

  /// An exam was chosen and this app has it, so there is something to narrow to.
  bool get hasExam => examConfigured && examTrack != null;
  bool matchesMyExam(Question q) {
    if (!hasExam) return true;
    // Practice samples have no exam of their own, only a subject.
    if (!q.hasPaper) return examSubjects.contains(q.subject);
    final track = examTrack!;
    final sources = ((state['settings']['mobileExamSources'] as List?) ?? [])
        .cast<String>();
    final allowed = examSourcesOf(track);
    return examSubjects.contains(q.subject) &&
        allowed.contains(q.data['examType']) &&
        // A restored selection may predate a track's restriction to one source.
        (!sources.any(allowed.contains) ||
            sources.contains(q.data['examType']));
  }

  ExamCategory? get examCategory => hasExam ? examCategoryOf(examTrack!) : null;

  /// Without a usable exam choice every scope shows the whole bank.
  bool inExamScope(Question q, ExamScope scope) => switch (scope) {
    ExamScope.all => true,
    ExamScope.mine => matchesMyExam(q),
    ExamScope.category =>
      examCategory == null || examCategoryOf(q.data) == examCategory,
  };

  /// The current exam first, then earlier ones. Exams this app does not have
  /// stay in the saved record but are not offered.
  List<ExamSelection> get recentExams {
    final byId = {for (final t in bank.tracks) t['id'] as String: t};
    final result = <ExamSelection>[];
    for (final exam in _examHistory(state['settings'] as Map)) {
      final track = byId[exam.trackId];
      if (track == null) continue;
      final allowed = examSourcesOf(track);
      final sources = exam.sources.where(allowed.contains).toList();
      result.add((
        trackId: exam.trackId,
        sources: sources.isEmpty ? allowed : sources,
      ));
    }
    return _latestExams(result);
  }

  // An older app can change the exam without updating the recent list.
  List<ExamSelection> _examHistory(Map settings) => [
    if (settings['mobileExamConfigured'] == true &&
        settings['trackId'] is String)
      (
        trackId: settings['trackId'] as String,
        sources: ((settings['mobileExamSources'] as List?) ?? [])
            .cast<String>()
            .toList(),
      ),
    ..._savedRecentExams(settings['mobileExamRecent']),
  ];

  List<StudyPaper> get myPapers =>
      bank.papers.where((paper) => matchesMyExam(paper.first)).toList();
  List<StudyPaper> get savedPapers {
    final library = state['mobileLibrary'] as Map;
    final papers = bank.papers
        .where((paper) => library[paper.id]?['saved'] == true)
        .toList();
    papers.sort(
      (a, b) => (library[b.id]['updatedAt'] as int).compareTo(
        library[a.id]['updatedAt'] as int,
      ),
    );
    return papers;
  }

  bool paperSaved(StudyPaper paper) =>
      state['mobileLibrary'][paper.id]?['saved'] == true;
  Map _paperGrades(StudyPaper paper) =>
      paperCheckpoint(paper)?['answers'] as Map? ?? progress;
  // Shelf progress counts questions the learner actually needs to answer.
  int paperDone(StudyPaper paper) {
    final grades = _paperGrades(paper);
    return paper.questions
        .where((q) => q.canPractice && grades.containsKey(q.id))
        .length;
  }

  int paperTotal(StudyPaper paper) =>
      paper.questions.where((q) => q.canPractice).length;
  List<Question> paperMistakes(StudyPaper paper) {
    final grades = _paperGrades(paper);
    return paper.questions
        .where((q) => q.canPractice && grades[q.id]?['correct'] == false)
        .toList();
  }

  int paperWrong(StudyPaper paper) {
    final grades = _paperGrades(paper);
    return paper.questions
        .where((q) => q.canPractice && grades[q.id]?['correct'] == false)
        .length;
  }

  int paperCorrect(StudyPaper paper) {
    final grades = _paperGrades(paper);
    return paper.questions
        .where((q) => q.canPractice && grades[q.id]?['correct'] == true)
        .length;
  }

  String paperStatus(StudyPaper paper) {
    final done = paperDone(paper);
    if (done >= paperTotal(paper) && done > 0) return '완료';
    if (paperCheckpoint(paper) != null || done > 0) return '풀이 중';
    return '미시작';
  }

  bool validCheckpoint(Map current) {
    final ids = current['ids'] as List;
    return ids.isNotEmpty &&
        ids.every(
          (id) =>
              bank.byId[id] != null &&
              current['revisions'][id] == bank.byId[id]!.revision,
        );
  }

  bool validPaperCheckpoint(StudyPaper paper, Map current) =>
      validCheckpoint(current) &&
      (current['ids'] as List).length == paper.questions.length &&
      List.generate(
        paper.questions.length,
        (i) => i,
      ).every((i) => current['ids'][i] == paper.questions[i].id);
  Map<String, dynamic>? paperCheckpoint(StudyPaper paper) {
    final current = state['mobilePaperSessions'][paper.id];
    final remote = state['mobileResume'][paper.id];
    if (remote != null && remote['i'] < paper.questions.length) {
      final candidate =
          current is Map<String, dynamic> &&
              validPaperCheckpoint(paper, current)
          ? Map<String, dynamic>.of(current)
          : _newCheckpoint(paper);
      if (paperHash(candidate) == remote['h']) {
        candidate['index'] = remote['i'];
        return candidate;
      }
    }
    return current is Map<String, dynamic> &&
            validPaperCheckpoint(paper, current)
        ? current
        : null;
  }

  List<StudyPaper> get recentPapers {
    final ids = <String>{};
    for (final a in attempts.reversed) {
      final paper = bank.paperForQuestion[a['questionId']];
      if (paper != null) ids.add(paper.id);
      if (ids.length >= 5) break;
    }
    return ids.map((id) => bank.paperById[id]!).toList();
  }

  List<Question> dueQuestions({bool myExamOnly = false, DateTime? now}) {
    final today = dayKey(now ?? DateTime.now());
    final result = bank.questions
        .where(
          (q) =>
              !q.autoCredit &&
              q.key.isNotEmpty &&
              progress[q.id] != null &&
              (progress[q.id]['due'] as String).compareTo(today) <= 0 &&
              (!myExamOnly || matchesMyExam(q)),
        )
        .toList();
    result.sort(
      (a, b) => (progress[a.id]['due'] as String).compareTo(
        progress[b.id]['due'] as String,
      ),
    );
    return result;
  }

  int? reviewMinutes(int count) {
    final samples =
        attempts.reversed
            .where(
              (a) =>
                  a['elapsedMs'] is int &&
                  a['elapsedMs'] >= 5000 &&
                  a['elapsedMs'] <= 1800000,
            )
            .take(100)
            .map((a) => a['elapsedMs'] as int)
            .toList()
          ..sort();
    if (samples.length < 3 || count == 0) return null;
    return max(1, (samples[samples.length ~/ 2] * count / 60000).ceil());
  }

  Future<void> configureExam(String trackId, List<String> sources) async {
    final track = bank.tracks.firstWhere((t) => t['id'] == trackId);
    final allowed = examSourcesOf(track);
    if (sources.isEmpty || sources.any((s) => !allowed.contains(s))) {
      throw const FormatException('시행처를 하나 이상 선택해 주세요.');
    }
    await change((s) {
      final settings = s['settings'] as Map;
      final recent = _latestExams([
        (trackId: trackId, sources: sources),
        ..._examHistory(settings),
      ]);
      settings['mobileExamRecent'] = [
        for (final e in recent) {'trackId': e.trackId, 'sources': e.sources},
      ];
      settings['trackId'] = trackId;
      settings['programId'] = track['programId'] ?? 'civil-service';
      settings['mobileExamSources'] = sources;
      settings['mobileExamConfigured'] = true;
      for (final key in [
        'trackId',
        'programId',
        'mobileExamSources',
        'mobileExamConfigured',
        'mobileExamRecent',
      ]) {
        s['edits']['setting:$key'] = DateTime.now().millisecondsSinceEpoch;
      }
    });
  }

  bool paperPinned(StudyPaper paper) =>
      state['mobileLibrary'][paper.id]?['pinned'] == true;
  int addedAt(StudyPaper paper) {
    final entry = state['mobileLibrary'][paper.id];
    return entry?['addedAt'] is int
        ? entry['addedAt'] as int
        : entry?['updatedAt'] as int? ?? 0;
  }

  // A pin has its own sync mark and must not reorder the shelf.
  Future<void> pinPaper(StudyPaper paper, bool pinned) => change((s) {
    final entry = s['mobileLibrary'][paper.id];
    if (entry?['saved'] == true) entry['pinned'] = pinned;
  });

  Future<void> removePapers(Iterable<StudyPaper> papers) => change((s) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final paper in papers) {
      s['mobileLibrary'][paper.id] = {'saved': false, 'updatedAt': now};
    }
  });

  Future<void> savePaper(StudyPaper paper, bool saved) => saved
      ? change((s) {
          _rememberPaper(s, paper);
        })
      : removePapers([paper]);

  void _rememberPaper(Map<String, dynamic> s, StudyPaper paper) {
    final old = s['mobileLibrary'][paper.id];
    final now = DateTime.now().millisecondsSinceEpoch;
    s['mobileLibrary'][paper.id] = {
      'saved': true,
      'updatedAt': now,
      'addedAt': old?['saved'] == true
          ? old['addedAt'] ?? old['updatedAt']
          : now,
      if (old?['saved'] == true && old['pinned'] == true) 'pinned': true,
    };
  }

  Map<String, dynamic> _newCheckpoint(StudyPaper paper) => {
    'ids': paper.questions.map((q) => q.id).toList(),
    'index': 0,
    'revisions': {for (final q in paper.questions) q.id: q.revision},
    'answers': <String, dynamic>{},
    'paperId': paper.id,
    'label': paper.title,
    'mode': 'paper',
  };
  Future<void> openPaper(StudyPaper paper, {bool restart = false}) => change((
    s,
  ) {
    archivePaperSession(s);
    final prior = restart ? null : paperCheckpoint(paper);
    final current = prior == null ? _newCheckpoint(paper) : copyRecords(prior);
    s['mobileResume'].remove(paper.id);
    current['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
    s['mobileSession'] = current;
    _rememberPaper(s, paper);
    archivePaperSession(s);
  }, needs: paper.questions);
}
