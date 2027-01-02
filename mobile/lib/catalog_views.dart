part of 'main.dart';

String examGroup(String source) => switch (source) {
  'national' || 'local' || 'regional9' => '9급',
  'national7' || 'local7' || 'psat7' => '7급',
  'realtor-stage1' || 'realtor-stage2' => '공인중개사',
  'hann' => '한능검',
  'driving' => '운전면허',
  _ => sourceLabelV2(source),
};

enum _Layout { compact, large, list }

enum _Facet { category, exam, source, track, subject, year }

extension _CatalogViews on _HomeState {
  Widget catalogTitle() {
    final (title, active, controller) = switch (tab) {
      2 => ('내 책장', shelf.searching, shelf.search),
      3 => ('복습', revisions.searching, revisions.search),
      _ => (
        isTechnicalProgram(c.examTrack?['programId']) ? '필기 연습' : '기출문제',
        searching,
        librarySearch,
      ),
    };
    return AnimatedSwitcher(
      key: ValueKey(tab),
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) => SizeTransition(
        axis: Axis.horizontal,
        alignment: Alignment.centerRight,
        sizeFactor: animation,
        child: child,
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerRight,
        children: [...previous, ?current],
      ),
      child: active
          ? TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: tab == 3 ? '문제 미리보기, 과목, 시험명' : '시험명, 과목, 연도',
                border: InputBorder.none,
              ),
              onChanged: (_) => updateView(() {
                if (tab == 2) shelf.top();
                if (tab == 3) revisions.top();
              }),
            )
          : Align(
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
    );
  }

  Widget catalogShortcuts() => PopupMenuButton<VoidCallback>(
    tooltip: '기출문제 바로가기',
    icon: const Icon(Icons.more_horiz),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(value: openFinder, child: const Text('문항별 검색')),
      if (scope == ExamScope.all || c.examTrack?['id'] == 'driving-ko')
        PopupMenuItem(
          value: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const DrivingPractice()),
          ),
          child: const Text('운전면허 유형별 추가 연습'),
        ),
      if (scope == ExamScope.all || c.examCategory != ExamCategory.certificate)
        PopupMenuItem(
          value: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => ExamGuides(controller: c)),
          ),
          child: const Text('공식 문제지와 함께 보는 기출 해설집'),
        ),
    ],
  );

  Widget catalogSearchButton() => IconButton(
    tooltip: searching ? '검색 닫기' : '시험지 검색',
    icon: Icon(searching ? Icons.close : Icons.search),
    onPressed: () => updateView(() {
      if (catalogScroll.hasClients) catalogScroll.jumpTo(0);
      searching = !searching;
      if (!searching) librarySearch.clear();
    }),
  );

  Widget libraryV2() {
    var papers = c.bank.papers
        .where((p) => c.inExamScope(p.first, scope))
        .toList();
    final rows = <Widget>[];
    // Each row is derived from the papers left by the preceding choices.
    bool facet(
      _Facet key,
      String name,
      String Function(StudyPaper) label, {
      Map<String, Set<String>>? tracks,
    }) {
      final values =
          tracks?.keys.toList() ?? papers.map(label).toSet().toList();
      if (values.length < 2) return true;
      final selected = catalogFilters[key];
      rows.add(
        SingleChildScrollView(
          key: ValueKey((
            key,
            catalogFilters.entries
                .where((e) => e.key.index < key.index)
                .map((e) => e.value)
                .join('|'),
            scope,
          )),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final value in <String?>[null, ...values])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(value ?? '전체 $name'),
                    showCheckmark: false,
                    selected: value == selected,
                    visualDensity: VisualDensity.compact,
                    selectedColor: pine,
                    labelStyle: TextStyle(
                      color: value == selected ? Colors.white : pine,
                      fontSize: 13,
                    ),
                    onSelected: (on) => updateView(() {
                      catalogFilters.removeWhere(
                        (k, _) => k.index >= key.index,
                      );
                      if (on && value != null) catalogFilters[key] = value;
                    }),
                  ),
                ),
            ],
          ),
        ),
      );
      if (selected == null) return false;
      papers = papers
          .where(
            (p) => tracks == null
                ? label(p) == selected
                : tracks[selected]!.contains(p.subject),
          )
          .toList();
      return true;
    }

    if (facet(
          _Facet.category,
          '분류',
          (p) => examCategoryOf(p.first.data)?.label ?? p.program,
        ) &&
        facet(_Facet.exam, '시험', (p) => examGroup(p.source)) &&
        facet(_Facet.source, '시행처', (p) => sourceLabelV2(p.source))) {
      if (papers.isNotEmpty &&
          papers.first.program == 'civil-service' &&
          (!c.hasExam || scope != ExamScope.mine)) {
        final subjects = papers.map((p) => p.subject).toSet();
        final tracks = <String, Set<String>>{};
        for (final t in c.bank.tracks) {
          if (!examSourcesOf(t).contains(papers.first.source)) continue;
          final available = examSubjectsOf(t).intersection(subjects);
          if (available.isNotEmpty) tracks[t['name'] as String] = available;
        }
        facet(_Facet.track, '직렬', (p) => p.subject, tracks: tracks);
      }
      facet(_Facet.subject, '과목', (p) => p.subjectName);
    }
    facet(_Facet.year, '연도', (p) => '${p.year}년');
    final query = librarySearch.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      papers = papers
          .where(
            (p) => '${p.title} ${p.booklet} ${p.coverTitle}'
                .toLowerCase()
                .contains(query),
          )
          .toList();
    }
    // Saved PDFs appear alongside the built-in history papers.
    final history =
        papers.isNotEmpty &&
        papers.every((p) => p.source == 'hann') &&
        query.isEmpty;
    final sevenAgency =
        papers.isEmpty ||
            query.isNotEmpty ||
            !papers.every((p) => p.source == papers.first.source)
        ? null
        : switch (papers.first.source) {
            'national7' => '국가직 7급',
            'local7' => '지방직 7급',
            'psat7' => '7급 PSAT',
            _ => null,
          };
    final rounds = [
      for (final p in papers) ?RegExp(r'제(\d+)회').firstMatch(p.title)?[1],
    ]..sort();
    final groups = <int, List<StudyPaper>>{};
    for (final p in papers) {
      (groups[p.year] ??= []).add(p);
    }
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final large = catalogLayout == _Layout.large;
        final tabletWidth = width / scale.clamp(1, 2);
        final columns = _isTablet(context) && tabletWidth >= 470
            ? (large
                  ? (tabletWidth / 195).floor().clamp(2, 6)
                  : (tabletWidth / 112).round().clamp(5, 10))
            : large
            ? (width < 360 ? 1 : 2)
            : switch (width / scale.clamp(1, 2)) {
                >= 740 => 6,
                >= 580 => 5,
                >= 370 => 4,
                >= 280 => 3,
                _ => 2,
              };
        final tileWidth = (width - 32 - 8 * (columns - 1)) / columns;
        return CustomScrollView(
          controller: catalogScroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (c.hasExam)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: scopeChips(updateView),
                      )
                    else if (c.bank.tracks.isNotEmpty)
                      TextButton.icon(
                        onPressed: c.busy ? null : chooseExamV2,
                        icon: const Icon(Icons.flag_outlined, size: 18),
                        label: const Text('내 시험을 골라 맞는 자료만 보기'),
                      ),
                    ...rows,
                    if (sevenAgency != null)
                      ListTile(
                        leading: const Icon(Icons.edit_note),
                        title: Text('$sevenAgency 이전 연도 답안지'),
                        subtitle: const Text('공식 문제지를 보며 답을 입력하고 채점할 수 있어요.'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => PaperCatalog(
                              controller: c,
                              papers: loadPaperCatalog(),
                              agency: sevenAgency,
                            ),
                          ),
                        ),
                      ),
                    if (history) ...[
                      _HannEntry(controller: c),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.shuffle),
                        label: const Text('선택한 회차로 시대별 연습'),
                        onPressed: c.busy
                            ? null
                            : () => chooseHannPractice(
                                papers.expand((p) => p.questions),
                              ),
                      ),
                      Card(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        child: ListTile(
                          title: const Text('문제지 보며 풀기 · 55·57~79회'),
                          subtitle: const Text(
                            '공식 문제지를 열고 답을 입력하면 채점과 해설을 볼 수 있어요.',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => PaperCatalog(
                                controller: c,
                                papers: loadPaperCatalog(),
                                agency: '국사편찬위원회',
                                subject:
                                    papers.every(
                                      (p) => p.subject == 'hann-basic-history',
                                    )
                                    ? '기본'
                                    : '심화',
                              ),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        rounds.length > 5
                            ? '앱에서 바로 풀기 · ${rounds.length}회분'
                            : "앱에서 바로 풀기 · ${rounds.join('·')}회",
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '총 ${papers.length}권 · ${papers.fold<int>(0, (n, p) => n + p.questions.length)}문항',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                        if (catalogFilters.isNotEmpty || query.isNotEmpty)
                          IconButton(
                            tooltip: '필터 초기화',
                            icon: const Icon(Icons.refresh),
                            onPressed: () => updateView(() {
                              catalogFilters.clear();
                              librarySearch.clear();
                            }),
                          ),
                        for (final (layout, icon, title) in [
                          (_Layout.compact, Icons.grid_on, '작은 표지'),
                          (_Layout.large, Icons.grid_view, '큰 표지'),
                          (_Layout.list, Icons.view_list_outlined, '목록'),
                        ])
                          IconButton(
                            tooltip: title,
                            icon: Icon(icon, size: 21),
                            color: catalogLayout == layout
                                ? pine
                                : Colors.black38,
                            onPressed: () =>
                                updateView(() => catalogLayout = layout),
                          ),
                      ],
                    ),
                    if (papers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Text('조건에 맞는 수록 시험지가 없어요. 필터나 시험 범위를 바꿔보세요.'),
                      ),
                  ],
                ),
              ),
            ),
            for (final group in groups.entries) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Text(
                    '${group.key}년 · ${group.value.length}권',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: pine,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                sliver: catalogLayout == _Layout.list
                    ? SliverList.builder(
                        itemCount: group.value.length,
                        itemBuilder: (_, i) => catalogTile(group.value[i]),
                      )
                    : SliverGrid.builder(
                        itemCount: group.value.length,
                        itemBuilder: (_, i) => catalogTile(group.value[i]),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 10,
                          mainAxisExtent: large
                              ? tileWidth / _PaperCover.ratio + 12 + 54 * scale
                              : 138 + 18 * scale,
                        ),
                      ),
              ),
            ],
            SliverToBoxAdapter(
              child: Column(
                children: [
                  const Text(
                    '기사·기능사 필기는 자체 제작 연습문제입니다.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  TextButton(
                    onPressed: openFinder,
                    child: const Text('예제·즐겨찾기 문항으로 찾아보기'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget catalogTile(StudyPaper p) {
    void open() => paperDetailsV2(p);
    void save() => togglePaperV2(p);
    if (catalogLayout == _Layout.large) {
      return _PaperTile(paper: p, controller: c, onOpen: open, onSave: save);
    }
    final saved = c.paperSaved(p);
    final bookmark = IconButton(
      tooltip: saved ? '책장에서 빼기' : '내 책장에 담기',
      onPressed: c.busy ? null : save,
      icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, size: 19),
    );
    final progress = '${c.paperDone(p)}/${c.paperTotal(p)}';
    if (catalogLayout == _Layout.list) {
      return ListTile(
        title: Text(p.title),
        subtitle: Text('${p.cardLabel} · $progress'),
        trailing: bookmark,
        onTap: open,
      );
    }
    return compactCover(p, open, bookmark, progress, p.cardLabel);
  }

  Widget compactCover(
    StudyPaper p,
    VoidCallback open,
    Widget bookmark,
    String progress,
    String caption,
  ) {
    Widget line(String text, double size, {bool bold = false}) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: TextStyle(
          fontSize: size,
          color: Colors.white,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
    return InkWell(
      onTap: open,
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: coverColor(p),
                borderRadius: BorderRadius.circular(9),
                border: const Border(
                  left: BorderSide(color: Colors.black12, width: 5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: line('${p.year}', 12)),
                        IconTheme(
                          data: const IconThemeData(color: Colors.white),
                          child: bookmark,
                        ),
                      ],
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: line(
                                p.coverTitle.replaceAll('\n', ' '),
                                12,
                              ),
                            ),
                            Expanded(
                              child: line(p.subjectName, 17, bold: true),
                            ),
                            Expanded(child: line(progress, 12)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
