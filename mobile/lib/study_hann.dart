part of 'study.dart';

bool isHannProfile(Object? profile) =>
    profile == 'hann-advanced' || profile == 'hann-basic';

String hannGrade(num score, {required bool basic}) {
  if (score < 60) return '급수 기준 미달';
  final rank = score >= 80
      ? 1
      : score >= 70
      ? 2
      : 3;
  return '${basic ? rank + 3 : rank}급';
}

extension HannBank on QuestionBank {
  bool hasHannPaper(HannPaper paper) => byId.containsKey(
    'hann-${paper.round}-${paper.basic ? "basic" : "advanced"}-1',
  );

  /// Rebuild the derived paper indexes together. Existing IDs and SQLite
  /// sessions stay intact even when a PDF is removed or later reinstalled.
  QuestionBank _withHann(List<Question> added, {String? remove}) {
    final rows = [
      for (final q in questions)
        if (remove == null || q.data['examId'] != remove) q,
      ...added,
    ];
    final basic = rows.any((q) => q.data['profileId'] == 'hann-basic');
    final profiles = Map<String, dynamic>.of(examRules['profiles'] ?? {});
    profiles.remove('hann-basic');
    if (basic) {
      profiles['hann-basic'] = {
        'programId': 'hann',
        'optionCount': 4,
        'questionsPerSubject': 50,
        'scoreMode': 'points',
        'minutes': 70,
        'maxPoints': 100,
      };
    }
    final result = QuestionBank(
      version,
      [
        for (final s in subjects)
          if (s['id'] != 'hann-basic-history') s,
        if (basic)
          {
            ...subjects.firstWhere((s) => s['id'] == 'hann-history'),
            'id': 'hann-basic-history',
            'name': '한국사 기본',
            'description': '한국사능력검정시험 기본',
          },
      ],
      rows,
      tracks: [
        for (final t in tracks)
          if (t['id'] != 'hann-basic') t,
        if (basic)
          {
            'id': 'hann-basic',
            'programId': 'hann',
            'profileId': 'hann-basic',
            'grade': '한능검',
            'name': '기본',
            'source': 'hann',
            'subjectIds': ['hann-basic-history'],
            'available': true,
          },
      ],
      examRules: {...examRules, 'profiles': profiles},
      assets: _assets,
      maxPacks: _maxPacks,
    );
    result._loaded.addAll(_loaded);
    return result;
  }

  Future<QuestionBank> restoreHann({
    HannFiles? storage,
    AssetBundle? bundle,
  }) async {
    final files = storage ?? await HannFiles.open();
    final added = <Question>[];
    for (final paper in await HannPaper.catalog(bundle: bundle)) {
      if (hasHannPaper(paper)) continue;
      try {
        if (await files.matches(files.file(paper), paper)) {
          added.addAll(
            (await paper.records(bundle: bundle)).map(Question.hann),
          );
        }
      } on FileSystemException {
        // A missing optional paper must never stop the bundled bank loading.
        continue;
      } on FormatException {
        continue;
      }
    }
    return added.isEmpty ? this : _withHann(added);
  }
}

extension HannStudy on StudyController {
  /// Backup files keep IDs and answers, never the original question papers.
  List<int> missingHannRounds(Map? run) {
    if (run == null || !isHannProfile(run['profile'])) return const [];
    final level = run['profile'] == 'hann-basic' ? 'basic' : 'advanced';
    final rounds = <int>{};
    for (final id in run['ids'] as List) {
      if (bank.byId.containsKey(id) || id is! String) continue;
      final parts = id.split('-');
      if (parts.length != 4 || parts.first != 'hann' || parts[2] != level) {
        continue;
      }
      final n = int.tryParse(parts[1]);
      if (n != null && n >= 55 && n <= 79) rounds.add(n);
    }
    return rounds.toList()..sort((a, b) => b.compareTo(a));
  }

  bool usingHannPaper(HannPaper paper) {
    bool uses(Map? run) =>
        run != null &&
        (run['ids'] as List).any(
          (id) => bank.byId[id]?.data['examId'] == paper.examId,
        );
    return uses(activeMock) || uses(session);
  }
}
