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

  bool get hasBundledHistory =>
      questions.any((q) => q.hannPaper?.assets != null);

  /// Keep legacy IDs and grading revisions. Only the image source changes.
  Future<QuestionBank> withBundledHistory({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final papers = await HannPaper.catalog(bundle: assets);
    final added = <Question>[];
    for (final entry in papers) {
      if (hasHannPaper(entry)) continue;
      final paper = HannPaper(entry.meta, assets: assets);
      added.addAll((await paper.records(bundle: assets)).map(Question.hann));
    }
    return added.isEmpty ? this : _withHann(added);
  }

  Future<QuestionBank> restoreHann({
    HannFiles? storage,
    AssetBundle? bundle,
  }) async {
    final files = storage ?? await HannFiles.open();
    final added = <Question>[];
    final papers = await HannPaper.catalog(bundle: bundle);
    if (storage == null) await files.clearInterruptedPicks(papers);
    for (final paper in papers) {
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
  Map<String, List<int>> missingHannPapers(Iterable<dynamic> ids) {
    // A regular drill can span both levels and has no mock profile.
    final missing = <String, Set<int>>{};
    for (final id in ids) {
      if (id is! String ||
          !id.startsWith('hann-') ||
          bank.byId.containsKey(id)) {
        continue;
      }
      final parts = id.split('-');
      if (parts.length != 4) continue;
      final round = int.tryParse(parts[1]);
      final number = int.tryParse(parts[3]);
      if (round == null || number == null || number < 1 || number > 50) {
        continue;
      }
      if (parts[2] == 'basic' &&
          const {
            79,
            77,
            75,
            73,
            71,
            69,
            67,
            66,
            64,
            63,
            61,
            60,
            58,
            57,
            55,
          }.contains(round)) {
        (missing['기본'] ??= {}).add(round);
      } else if (parts[2] == 'advanced' && round >= 57 && round <= 79) {
        (missing['심화'] ??= {}).add(round);
      }
    }
    return {
      for (final entry in missing.entries)
        entry.key: entry.value.toList()..sort((a, b) => b.compareTo(a)),
    };
  }

  List<int> missingHannRounds(Map? run) {
    if (run == null || !isHannProfile(run['profile'])) return const [];
    final level = run['profile'] == 'hann-basic' ? '기본' : '심화';
    return missingHannPapers(run['ids'] as List)[level] ?? const [];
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

enum HannPracticeFilter {
  all('전체 문제'),
  newOnly('안 푼 문제'),
  wrong('최근 오답'),
  saved('즐겨찾기');

  const HannPracticeFilter(this.label);
  final String label;
}

class HannEraProgress {
  int correct = 0;
  int wrong = 0;
  int unseen = 0;
  int get attempted => correct + wrong;
  int get total => attempted + unseen;
  int? get accuracy =>
      attempted == 0 ? null : (100 * correct / attempted).round();
}

/// A short, untimed set from either the library selection or my history track.
/// Never count automatic credits as practice or evidence of mastery.
class HannPracticePool {
  HannPracticePool(
    Iterable<Question> candidates,
    String profile,
    HannPracticeFilter filter,
    StudyController controller, {
    String? kind,
  }) {
    final stars = controller.bookmarks.toSet();
    final seen = <String>{};
    for (final q in candidates) {
      final era = q.data['unit'];
      if (!isHannProfile(profile) ||
          q.data['profileId'] != profile ||
          !q.official ||
          q.autoCredit ||
          q.key.isEmpty ||
          !HannPaper.eras.containsValue(era) ||
          !seen.add(q.id)) {
        continue;
      }
      final type = q.hannLayout?.kind ?? _bundledKind(q.id);
      kinds[type] = (kinds[type] ?? 0) + 1;
      if (kind != null && kind != type) continue;
      final progress = controller.progress[q.id];
      final summary = results[era as String] ??= HannEraProgress();
      final latest = progress?['correct'];
      if (latest == true) {
        summary.correct++;
      } else if (latest == false) {
        summary.wrong++;
      } else {
        summary.unseen++;
      }
      final include = switch (filter) {
        HannPracticeFilter.all => true,
        HannPracticeFilter.newOnly => latest == null,
        HannPracticeFilter.wrong => latest == false,
        HannPracticeFilter.saved => stars.contains(q.id),
      };
      if (include) (groups[era] ??= []).add(q);
    }
  }
  // Bundled papers have no image layout. Keep their classification available
  // offline before the body text pack has been loaded.
  static String _bundledKind(String id) =>
      HannLayout.kinds[switch (id) {
        'hann-80-advanced-44' ||
        'hann-81-advanced-10' ||
        'hann-81-advanced-20' ||
        'hann-81-advanced-24' ||
        'hann-81-advanced-32' ||
        'hann-81-advanced-39' ||
        'hann-81-advanced-43' => 1,
        'hann-81-advanced-7' => 2,
        'hann-81-advanced-21' => 4,
        'hann-81-advanced-36' => 5,
        _ => 0,
      }];
  final kinds = <String, int>{};
  // Counts always cover the selected papers, even under a progress filter.
  final results = <String, HannEraProgress>{};
  final groups = <String, List<Question>>{};
  int count(Set<String> eras) => groups.entries
      .where((e) => eras.isEmpty || eras.contains(e.key))
      .fold(0, (sum, e) => sum + e.value.length);

  /// Rotate through selected eras, then through papers within each era.
  List<Question> draw(Set<String> eras, int count, {Random? random}) {
    final dice = random ?? Random();
    final rows = <List<List<Question>>>[];
    for (final entry in groups.entries) {
      if (eras.isNotEmpty && !eras.contains(entry.key)) continue;
      final papers = <String, List<Question>>{};
      for (final q in entry.value) {
        (papers[q.data['examId'] as String] ??= []).add(q);
      }
      rows.add(
        [for (final paper in papers.values) paper..shuffle(dice)]
          ..shuffle(dice),
      );
    }
    rows.shuffle(dice);
    final result = <Question>[];
    while (result.length < count && rows.isNotEmpty) {
      final row = rows.removeAt(0);
      final paper = row.removeAt(0);
      result.add(paper.removeLast());
      if (paper.isNotEmpty) row.add(paper);
      if (row.isNotEmpty) rows.add(row);
    }
    return result;
  }
}
