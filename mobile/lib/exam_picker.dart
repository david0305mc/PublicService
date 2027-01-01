part of 'main.dart';

String _amountLabel(List<StudyPaper> papers) {
  final questions = papers.fold<int>(0, (n, p) => n + p.questions.length);
  final digits = questions.toString().replaceAllMapped(
    RegExp(r'(?<=\d)(?=(\d{3})+$)'),
    (_) => ',',
  );
  return '${papers.length}권 · $digits문항';
}

/// Step one: a recent exam, or the category to choose from.
class ExamPicker extends StatefulWidget {
  const ExamPicker({
    super.key,
    required this.controller,
    required this.onPicked,
    this.onSkip,
  });
  final StudyController controller;
  final Future<void> Function(ExamSelection) onPicked;

  /// Set only on first launch, where the exam can be chosen later.
  final Future<void> Function()? onSkip;
  @override
  State<ExamPicker> createState() => _ExamPickerState();
}

class _ExamPickerState extends State<ExamPicker> {
  bool working = false;
  StudyController get c => widget.controller;

  Future<void> save(Future<void> Function() action) async {
    if (working || c.busy) return;
    setState(() => working = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_failure(error, '저장하지 못했습니다. 다시 시도해 주세요.'))),
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> open(ExamCategory category) async {
    final picked = await Navigator.push<ExamSelection>(
      context,
      MaterialPageRoute(
        builder: (_) => _ExamDetail(controller: c, category: category),
      ),
    );
    if (picked != null && mounted) await save(() => widget.onPicked(picked));
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.onSkip != null;
    final recent = c.recentExams;
    final categories = ExamCategory.values.where(
      (v) => c.bank.tracks.any((t) => examCategoryOf(t) == v),
    );
    return Scaffold(
      appBar: AppBar(title: Text(first ? '시험 선택' : '시험 변경')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              '어떤 시험을 준비하세요?',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              first
                  ? '고른 시험의 자료부터 보여드려요. 나중에 홈에서 바꿀 수 있어요.'
                  : '시험을 바꿔도 책장과 학습 기록은 그대로 남아 있어요.',
              style: const TextStyle(color: Colors.black54, height: 1.6),
            ),
            const SizedBox(height: 22),
            if (recent.isNotEmpty) ...[
              const Text(
                '최근 시험',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final (i, exam) in recent.indexed) recentTile(exam, i),
              const SizedBox(height: 14),
              const Text(
                '다른 시험 찾기',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
            ],
            for (final category in categories)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE5EFE7),
                    child: Icon(switch (category) {
                      ExamCategory.civil => Icons.account_balance_outlined,
                      ExamCategory.certificate =>
                        Icons.workspace_premium_outlined,
                    }, color: pine),
                  ),
                  title: Text(
                    category.label,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(switch (category) {
                      ExamCategory.civil => '9급 · 8급 · 7급 · 5급',
                      ExamCategory.certificate => '한국사능력검정시험 · 공인중개사',
                    }),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: working ? null : () => open(category),
                ),
              ),
            if (first)
              TextButton(
                onPressed: working ? null : () => save(widget.onSkip!),
                child: const Text('나중에 고르기'),
              ),
          ],
        ),
      ),
    );
  }

  Widget recentTile(ExamSelection exam, int index) {
    final track = c.bank.tracks.firstWhere((t) => t['id'] == exam.trackId);
    final current = index == 0 && c.examTrack?['id'] == exam.trackId;
    final details = [
      if (examSourcesOf(track).length > 1)
        exam.sources.map(sourceLabelV2).join(' · '),
      if (current) '지금 선택한 시험',
    ].join(' · ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        selected: current,
        title: Text(
          examTitleOf(track),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: details.isEmpty ? null : Text(details),
        trailing: Icon(current ? Icons.check_circle : Icons.swap_horiz),
        onTap: working
            ? null
            : current
            ? () => Navigator.maybePop(context)
            : () => save(() => widget.onPicked(exam)),
      ),
    );
  }
}

/// Step two: the exact exam within a category. Pops with the choice.
class _ExamDetail extends StatefulWidget {
  const _ExamDetail({required this.controller, required this.category});
  final StudyController controller;
  final ExamCategory category;
  @override
  State<_ExamDetail> createState() => _ExamDetailState();
}

class _ExamDetailState extends State<_ExamDetail> {
  static const levels = ['9급', '8급', '7급', '5급'];
  static const offices = ['국가직', '지방직'];
  final search = TextEditingController();
  late List<Map<String, dynamic>> tracks;
  late Map<String, List<StudyPaper>> papers;
  // Choices made while browsing, so changing level and back loses nothing.
  final chosen = <String, String>{};
  final chosenSources = <String, Set<String>>{};
  String level = '';
  String office = offices.first;

  StudyController get c => widget.controller;
  bool get civil => widget.category == ExamCategory.civil;

  /// '국가직 7급' is level 7급 at office 국가직; 9급 has no office of its own.
  static (String, String) placeOf(Map<String, dynamic> track) {
    final grade = track['grade'] as String;
    final split = grade.split(' ');
    return split.length == 2 ? (split[1], split[0]) : (grade, '');
  }

  bool hasOffices(String level) =>
      tracks
          .where((t) => placeOf(t).$1 == level)
          .map((t) => placeOf(t).$2)
          .toSet()
          .length >
      1;
  String get group => civil ? '$level ${hasOffices(level) ? office : ''}' : '';
  String groupOf(Map<String, dynamic> track) {
    if (!civil) return '';
    final (level, office) = placeOf(track);
    return '$level ${hasOffices(level) ? office : ''}';
  }

  Map<String, dynamic>? get track =>
      tracks.where((t) => t['id'] == chosen[group]).firstOrNull;

  @override
  void initState() {
    super.initState();
    refreshPapers();
    if (!civil) c.addListener(onPapersChanged);
    for (final exam in c.recentExams.reversed) {
      final t = tracks.where((t) => t['id'] == exam.trackId).firstOrNull;
      if (t == null) continue;
      chosen[groupOf(t)] = exam.trackId;
      chosenSources[exam.trackId] = exam.sources.toSet();
      if (civil) showLevel(placeOf(t).$1, placeOf(t).$2);
    }
    if (civil && level.isEmpty) showLevel(levels.first);
  }

  void refreshPapers() {
    tracks = c.bank.tracks
        .where((t) => examCategoryOf(t) == widget.category)
        .toList();
    papers = {
      for (final t in tracks)
        t['id'] as String: c.papersFor(t, examSourcesOf(t)),
    };
  }

  // A user may leave the download screen while one verified file is saving.
  void onPapersChanged() {
    if (!mounted) return;
    setState(() {
      if (!c.busy) {
        refreshPapers();
        if (chosen[group] == 'hann-basic' && !hasBasic) chosen.remove(group);
      }
    });
  }

  bool get hasBasic => tracks.any((t) => t['id'] == 'hann-basic');

  Future<void> historyLibrary() async {
    if (c.busy) return;
    final picked = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => HannLibrary(
          controller: c,
          initialLevel: hasBasic && chosen[group] == 'hann-advanced'
              ? '심화'
              : '기본',
          setup: true,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      refreshPapers();
      if (picked != null && tracks.any((t) => t['id'] == picked)) {
        chosen[group] = picked;
      }
      if (chosen[group] == 'hann-basic' && !hasBasic) chosen.remove(group);
    });
  }

  Widget historySetup() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: c.busy ? null : historyLibrary,
          icon: const Icon(Icons.download_for_offline_outlined),
          label: Text(hasBasic ? '한능검 기출 관리' : '한능검 기본 문제지 추가'),
        ),
        if (!hasBasic)
          const Text(
            '기본 문제지를 한 회 이상 저장하면 기본을 선택할 수 있어요. 심화 80·81회는 앱에 들어 있어요.',
            style: TextStyle(height: 1.5, fontSize: 13),
          ),
      ],
    ),
  );

  @override
  void dispose() {
    if (!civil) c.removeListener(onPapersChanged);
    search.dispose();
    super.dispose();
  }

  void showLevel(String next, [String? nextOffice]) {
    level = next;
    if (hasOffices(next) && nextOffice != null) office = nextOffice;
    search.clear();
  }

  /// Offices that really have papers; a choice of one is no choice.
  List<String> sourceChoices(Map<String, dynamic> track) {
    final available = papers[track['id']]!.map((p) => p.source).toSet();
    final result = examSourcesOf(track).where(available.contains).toList();
    return result.length > 1 ? result : const [];
  }

  Set<String> sourcesOf(Map<String, dynamic> track) =>
      chosenSources[track['id']] ??= examSourcesOf(track).toSet();

  Iterable<Map<String, dynamic>> get visible {
    final query = search.text.trim().toLowerCase();
    return tracks.where(
      (t) =>
          groupOf(t) == group &&
          (query.isEmpty || examTitleOf(t).toLowerCase().contains(query)),
    );
  }

  Widget chips(
    String title,
    List<String> labels,
    String selected,
    ValueChanged<String> onSelected,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final label in labels)
            ChoiceChip(
              label: Text(label),
              selected: label == selected,
              onSelected: (on) {
                if (on) setState(() => onSelected(label));
              },
            ),
        ],
      ),
      const SizedBox(height: 16),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final rows = visible.toList();
    if (civil) {
      rows.sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    }
    return Scaffold(
      appBar: AppBar(title: Text('${widget.category.label} 시험')),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(
                child: civil
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          chips(
                            '급수',
                            levels
                                .where(
                                  (l) => tracks.any((t) => placeOf(t).$1 == l),
                                )
                                .toList(),
                            level,
                            showLevel,
                          ),
                          if (hasOffices(level))
                            chips(
                              '시행처',
                              offices,
                              office,
                              (v) => showLevel(level, v),
                            ),
                          TextField(
                            controller: search,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: '직렬 검색',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: '검색어 지우기',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () => setState(search.clear),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                      )
                    : const Padding(
                        padding: EdgeInsets.only(bottom: 14),
                        child: Text(
                          '준비하는 시험을 골라 주세요.',
                          style: TextStyle(color: Colors.black54),
                        ),
                      ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              sliver: rows.isEmpty
                  ? const SliverToBoxAdapter(
                      child: Text(
                        '찾는 직렬이 없어요. 다른 급수도 확인해 보세요.',
                        style: TextStyle(height: 1.7),
                      ),
                    )
                  : SliverList.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final t = rows[i];
                        if (t['id'] !=
                            (hasBasic ? 'hann-basic' : 'hann-advanced')) {
                          return trackTile(t);
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            trackTile(t),
                            if (!c.bank.hasBundledHistory) historySetup(),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: confirmBar(),
    );
  }

  Widget trackTile(Map<String, dynamic> t) {
    final selected = t['id'] == chosen[group];
    final own = papers[t['id']]!;
    final partial = c.missingSubjects(t).isNotEmpty;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        selected: selected,
        selectedTileColor: const Color(0xFFD7F5E7),
        title: Text(
          civil ? t['name'] as String : examTitleOf(t),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('${_amountLabel(own)}${partial ? ' · 일부 과목 수록' : ''}'),
        trailing: selected ? const Icon(Icons.check_circle) : null,
        onTap: () => setState(() => chosen[group] = t['id'] as String),
      ),
    );
  }

  Widget confirmBar() {
    final t = track;
    final choices = t == null ? const <String>[] : sourceChoices(t);
    final sources = t == null ? const <String>{} : sourcesOf(t);
    final included = t == null
        ? const <StudyPaper>[]
        : papers[t['id']]!.where((p) => sources.contains(p.source)).toList();
    return Material(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (choices.isNotEmpty)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final s in choices)
                      FilterChip(
                        label: Text(sourceLabelV2(s)),
                        selected: sources.contains(s),
                        onSelected: (on) => setState(
                          () => on ? sources.add(s) : sources.remove(s),
                        ),
                      ),
                  ],
                ),
              if (choices.isNotEmpty) const SizedBox(height: 6),
              Text(
                t == null
                    ? (civil ? '직렬을 골라 주세요.' : '시험을 골라 주세요.')
                    : included.isEmpty
                    ? '시행처를 하나 이상 골라 주세요.'
                    : '${examTitleOf(t)} · 수록 ${_amountLabel(included)}',
                style: const TextStyle(
                  color: pine,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: c.busy || t == null || included.isEmpty
                    ? null
                    : () => Navigator.pop<ExamSelection>(context, (
                        trackId: t['id'] as String,
                        sources: examSourcesOf(t)
                            .where(sources.contains)
                            .toList(),
                      )),
                child: const Text('이 시험으로 시작'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
