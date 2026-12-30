part of 'main.dart';

/// The 기출문제 screen: one row of tabs instead of a filter sheet.
/// My exam is split by subject; wider scopes by kind of exam, because they
/// hold too many subjects for one row.
extension _LibraryView on _HomeState {
  bool get _bySubject => c.hasExam && scope == ExamScope.mine;
  String _tabOf(StudyPaper p) => _bySubject ? p.subject : p.examKind;

  List<StudyPaper> get _scopePapers =>
      c.bank.papers.where((p) => c.inExamScope(p.first, scope)).toList();

  List<String> _tabIds(List<StudyPaper> pool) {
    final order = _bySubject ? c.examSubjectOrder : examKinds;
    int rank(String id) =>
        order.contains(id) ? order.indexOf(id) : order.length;
    final ids = pool.map(_tabOf).toSet().toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    // A single subject needs no choice.
    return ids.length < 2 ? const [] : ids;
  }

  /// Sources worth choosing between, in a fixed order. Every exam at once would
  /// list them all, so there a kind has to be chosen first.
  List<String> _sources(List<StudyPaper> pool) {
    if (!_bySubject && libraryTab == null) return const [];
    final found = pool.map((p) => p.source).toSet();
    final sources = _sourceNames.keys.where(found.contains).toList();
    return sources.length < 2 ? const [] : sources;
  }

  void _showLibrary(VoidCallback action) {
    updateView(action);
    if (libraryScroll.hasClients) libraryScroll.jumpTo(0);
  }

  void closeLibrarySearch() => _showLibrary(() {
    searchingLibrary = false;
    query = '';
    librarySearch.clear();
  });

  Future<void> openFinder() async {
    // The search field opens empty, so the last query must not linger.
    questionQuery = '';
    // The finder starts from the tab on screen. Its own choices stay there, so
    // the library never narrows by something it does not show.
    final before = scope;
    subject = _bySubject ? libraryTab : null;
    year = null;
    exam = null;
    searchText();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('문항별 검색')),
          body: StatefulBuilder(
            builder: (context, update) => ListenableBuilder(
              listenable: Listenable.merge([c, textSearch]),
              builder: (context, _) => practice(update: update),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    scope == before ? updateView(() {}) : _showLibrary(() {});
  }

  void _chooseScope(ExamScope value) => _showLibrary(() {
    scope = value;
    clearFilters();
  });

  List<(ExamScope, String)> get _scopeLabels => [
    (ExamScope.mine, '내 시험 · ${c.examTitle}'),
    (ExamScope.category, '${c.examCategory?.label ?? '같은 분류'} 전체'),
    (ExamScope.all, '모든 시험'),
  ];

  Widget scopeChips(void Function(VoidCallback) update) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final (value, label) in _scopeLabels)
        ChoiceChip(
          label: Text(label),
          selected: scope == value,
          onSelected: (on) {
            if (!on) return;
            update(() {
              scope = value;
              clearFilters();
            });
          },
        ),
    ],
  );

  Widget _scopeMenu() => MenuAnchor(
    menuChildren: [
      for (final (value, label) in _scopeLabels)
        MenuItemButton(
          leadingIcon: Icon(
            Icons.check,
            color: scope == value ? pine : Colors.transparent,
          ),
          onPressed: () => _chooseScope(value),
          child: Text(label),
        ),
      const Divider(height: 1),
      MenuItemButton(
        leadingIcon: const Icon(Icons.flag_outlined),
        onPressed: c.busy ? null : chooseExamV2,
        child: const Text('내 시험 바꾸기'),
      ),
    ],
    builder: (context, menu, _) => TextButton(
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        minimumSize: const Size(48, 48),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              _scopeLabels.firstWhere((s) => s.$1 == scope).$2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    ),
  );

  Widget _libraryTopRow() {
    if (searchingLibrary) {
      return TextField(
        controller: librarySearch,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: '예: 2025 국가직 국어',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            tooltip: '검색 닫기',
            onPressed: closeLibrarySearch,
            icon: const Icon(Icons.close),
          ),
        ),
        onChanged: (v) => _showLibrary(() => query = v.trim()),
      );
    }
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: c.hasExam
                ? _scopeMenu()
                : c.bank.tracks.isEmpty
                ? const SizedBox()
                : OutlinedButton.icon(
                    onPressed: c.busy ? null : chooseExamV2,
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('내 시험을 골라 맞는 자료만 보기'),
                  ),
          ),
        ),
        IconButton(
          tooltip: '시험지 검색',
          onPressed: () => updateView(() => searchingLibrary = true),
          icon: const Icon(Icons.search),
        ),
      ],
    );
  }

  Widget _libraryLink(IconData icon, String label, Widget page) =>
      TextButton.icon(
        icon: Icon(icon, size: 18),
        label: Text(label),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => page),
        ),
      );

  Widget libraryV2() {
    final pool = _scopePapers;
    final tabs = _tabIds(pool);
    final selected = tabs.contains(libraryTab) ? libraryTab : null;
    final inTab = pool
        .where((p) => selected == null || _tabOf(p) == selected)
        .toList();
    final sources = _sources(inTab);
    // Kept while a subject without that source is shown, but not applied.
    final source = sources.contains(librarySource) ? librarySource : null;
    // A search looks through the whole scope, whichever tab was open.
    final papers = query.isNotEmpty
        ? pool.where((p) => p.matchesSearch(query)).toList()
        : inTab.where((p) => source == null || p.source == source).toList();
    final byYear = <int, List<StudyPaper>>{};
    for (final p in papers) {
      (byYear[p.year] ??= []).add(p);
    }
    // With about one paper a year, headings would leave half of each row empty.
    final headings = papers.length > byYear.length * 1.5;
    final sections = headings ? byYear.values.toList() : [papers];
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;

    void moveTab(int step) {
      final next = (selected == null ? 0 : tabs.indexOf(selected) + 1) + step;
      if (query.isNotEmpty || next < 0 || next > tabs.length) return;
      _showLibrary(() => libraryTab = next == 0 ? null : tabs[next - 1]);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep room for the cover title, subject, year and save action.
        final columns = switch (constraints.maxWidth) {
          >= 650 => 3,
          < 360 => 1,
          _ => 2,
        };
        final width =
            (constraints.maxWidth - 40 - 14 * (columns - 1)) / columns;
        return GestureDetector(
          excludeFromSemantics: true,
          onHorizontalDragEnd: (drag) {
            final speed = drag.primaryVelocity ?? 0;
            if (speed.abs() > 300) moveTab(speed < 0 ? 1 : -1);
          },
          child: CustomScrollView(
            controller: libraryScroll,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                sliver: SliverToBoxAdapter(child: _libraryTopRow()),
              ),
              if (tabs.isNotEmpty && query.isEmpty)
                PinnedHeaderSliver(
                  child: Material(
                    color: paper,
                    child: _LibraryTabs(
                      labels: [
                        '전체',
                        for (final id in tabs)
                          _bySubject ? c.bank.subjectName(id) : id,
                      ],
                      index: selected == null ? 0 : tabs.indexOf(selected) + 1,
                      onTap: (i) => _showLibrary(
                        () => libraryTab = i == 0 ? null : tabs[i - 1],
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (sources.isNotEmpty && query.isEmpty)
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final id in [null, ...sources])
                              ChoiceChip(
                                label: Text(
                                  id == null ? '전체 시행처' : sourceLabelV2(id),
                                ),
                                selected: source == id,
                                onSelected: (_) =>
                                    _showLibrary(() => librarySource = id),
                              ),
                          ],
                        ),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '총 ${papers.length}권 · ${papers.fold<int>(0, (n, p) => n + p.questions.length)}문항',
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 13,
                            ),
                          ),
                          if (query.isEmpty &&
                              (scope == ExamScope.all ||
                                  c.examTrack?['id'] == 'driving-ko'))
                            _libraryLink(
                              Icons.directions_car_outlined,
                              '운전면허 유형별 연습',
                              const DrivingPractice(),
                            ),
                          if (query.isEmpty &&
                              (scope == ExamScope.all ||
                                  c.examCategory != ExamCategory.certificate))
                            _libraryLink(
                              Icons.menu_book_outlined,
                              '기출 해설집',
                              const ExamGuides(),
                            ),
                        ],
                      ),
                      if (papers.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Text(
                            query.isEmpty
                                ? '이 시험에는 아직 수록한 시험지가 없어요.'
                                : '‘$query’에 맞는 시험지가 없어요.',
                            style: const TextStyle(height: 1.8),
                          ),
                        ),
                      if (query.isNotEmpty &&
                          c.hasExam &&
                          scope != ExamScope.all)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => _chooseScope(ExamScope.all),
                            child: const Text('모든 시험에서 찾기'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              for (final section in sections) ...[
                if (headings)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                    sliver: SliverToBoxAdapter(
                      child: Semantics(
                        header: true,
                        child: Text(
                          '${section.first.year}년',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final paper = section[index];
                      return _PaperTile(
                        paper: paper,
                        controller: c,
                        onOpen: () => paperDetailsV2(paper),
                        onSave: () => togglePaperV2(paper),
                      );
                    }, childCount: section.length),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 12,
                      mainAxisExtent:
                          width / _PaperCover.ratio + 10 + 54 * scale,
                    ),
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    children: [
                      const Text(
                        '실제로 수록된 공식 기출 시험지만 표시합니다.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      TextButton(
                        onPressed: openFinder,
                        child: const Text('예제·즐겨찾기 문항으로 찾아보기'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A tab bar whose tabs change with the exam. The screen owns the choice.
class _LibraryTabs extends StatefulWidget {
  const _LibraryTabs({
    required this.labels,
    required this.index,
    required this.onTap,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;
  @override
  State<_LibraryTabs> createState() => _LibraryTabsState();
}

class _LibraryTabsState extends State<_LibraryTabs>
    with TickerProviderStateMixin {
  late TabController tabs = create();
  TabController create() => TabController(
    length: widget.labels.length,
    initialIndex: widget.index,
    vsync: this,
  );

  @override
  void didUpdateWidget(_LibraryTabs old) {
    super.didUpdateWidget(old);
    if (old.labels.join('\n') != widget.labels.join('\n')) {
      final previous = tabs;
      tabs = create();
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    } else if (tabs.index != widget.index) {
      tabs.animateTo(widget.index);
    }
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TabBar(
    controller: tabs,
    isScrollable: true,
    tabAlignment: TabAlignment.start,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    labelPadding: const EdgeInsets.symmetric(horizontal: 14),
    dividerColor: const Color(0xFFE0EAE6),
    labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    unselectedLabelStyle: const TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
    ),
    onTap: widget.onTap,
    tabs: [for (final label in widget.labels) Tab(text: label)],
  );
}
