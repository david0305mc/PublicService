part of 'main.dart';

enum _ShelfSort {
  studied('최근 학습순'),
  added('최근 추가순'),
  year('연도순'),
  progress('진행률순');

  const _ShelfSort(this.label);
  final String label;
}

class _ShelfOptions {
  final search = TextEditingController();
  final scroll = ScrollController();
  final selected = <String>{};
  String scope = '모든 시험', status = '전체';
  bool editing = false, searching = false, grid = false, hideDone = false;
  _ShelfSort sort = _ShelfSort.studied;
  void top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void endEdit() {
    editing = false;
    selected.clear();
  }

  void reset() {
    endEdit();
    scope = '모든 시험';
    status = '전체';
    hideDone = false;
    searching = false;
    search.clear();
  }
}

extension _ShelfViews on _HomeState {
  List<Widget> shelfActions(List<StudyPaper> saved) => [
    if (shelf.editing) ...[
      TextButton(
        onPressed: c.busy || shelf.selected.isEmpty
            ? null
            : () => removeFromShelf(
                saved.where((p) => shelf.selected.contains(p.id)).toList(),
              ),
        child: const Text('선택 제외'),
      ),
      TextButton(
        onPressed: () => updateView(shelf.endEdit),
        child: const Text('취소'),
      ),
    ] else if (saved.isNotEmpty || shelf.searching) ...[
      IconButton(
        tooltip: shelf.searching ? '검색 닫기' : '책장 검색',
        icon: Icon(shelf.searching ? Icons.close : Icons.search),
        onPressed: () => updateView(() {
          shelf.top();
          shelf.searching = !shelf.searching;
          if (!shelf.searching) shelf.search.clear();
        }),
      ),
      if (!shelf.searching)
        TextButton(
          onPressed: () => updateView(() {
            shelf.top();
            shelf.editing = true;
          }),
          child: const Text('편집'),
        ),
    ],
  ];

  Future<void> removeFromShelf(List<StudyPaper> papers) async {
    if (papers.isEmpty || c.busy) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('책장에서 ${papers.length}권을 제외할까요?'),
        content: const Text('풀이 기록과 오답, 이어 풀기 위치는 유지됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('제외하기'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    await perform(() => c.removePapers(papers));
    if (!mounted || papers.any(c.paperSaved)) return;
    updateView(() {
      shelf.endEdit();
      if (c.savedPapers.isEmpty) shelf.reset();
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('책장에서 ${papers.length}권을 제외했어요.')));
  }

  Widget shelfMenu(StudyPaper p, {bool cover = false}) {
    if (shelf.editing) {
      return Checkbox(
        value: shelf.selected.contains(p.id),
        onChanged: (_) => selectShelf(p),
        side: cover ? const BorderSide(color: Colors.white, width: 2) : null,
      );
    }
    final pinned = c.paperPinned(p);
    return PopupMenuButton<VoidCallback>(
      enabled: !c.busy,
      tooltip: '시험지 메뉴',
      icon: Icon(
        pinned ? Icons.push_pin : Icons.more_vert,
        color: cover ? Colors.white : pine,
        size: 20,
      ),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(value: () => inspectShelf(p), child: const Text('상세 보기')),
        PopupMenuItem(
          value: () => perform(() => c.pinPaper(p, !pinned)),
          child: Text(pinned ? '고정 해제' : '상단 고정'),
        ),
        if (c.paperDone(p) > 0)
          PopupMenuItem(
            value: () => startPaperV2(p, restart: true),
            child: const Text('처음부터 다시 풀기'),
          ),
        if (p.first.data['sourceUrl'] != null)
          PopupMenuItem(
            value: () =>
                perform(() => openSource(p.first.data['sourceUrl'] as String?)),
            child: const Text('공식 문제 원본'),
          ),
        PopupMenuItem(
          value: () => removeFromShelf([p]),
          child: const Text('책장에서 제외'),
        ),
      ],
    );
  }

  void selectShelf(StudyPaper p) => updateView(() {
    if (!shelf.selected.remove(p.id)) shelf.selected.add(p.id);
  });

  double shelfRatio(StudyPaper p) {
    final total = c.paperTotal(p);
    return total == 0 ? 0 : c.paperDone(p) / total;
  }

  void inspectShelf(StudyPaper p) {
    if (shelf.editing) {
      selectShelf(p);
    } else if (_twoPanes(context)) {
      updateView(() => tabletPaperId = p.id);
    } else {
      paperDetailsV2(p);
    }
  }

  Widget shelfRow(StudyPaper p, {bool focused = false}) {
    final done = c.paperDone(p), total = c.paperTotal(p);
    final wrong = c.paperMistakes(p);
    final completed = total > 0 && done >= total;
    final retry = completed && wrong.isNotEmpty;
    final resume = !completed && c.paperCheckpoint(p) != null;
    final label = retry
        ? '오답 풀기'
        : completed
        ? '다시 풀기'
        : resume
        ? '이어 풀기'
        : '학습 시작';
    final selected = shelf.selected.contains(p.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: selected || focused ? const Color(0xFFE2F6EE) : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => inspectShelf(p),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Row(
            children: [
              if (MediaQuery.sizeOf(context).width >= 350 &&
                  MediaQuery.textScalerOf(context).scale(1) < 1.4) ...[
                SizedBox(
                  width: 76,
                  child: _PaperCover(paper: p, compact: true),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            p.title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              height: 1.32,
                            ),
                          ),
                        ),
                        shelfMenu(p),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: LinearProgressIndicator(
                        value: shelfRatio(p),
                        backgroundColor: const Color(0xFFE1EFEA),
                        color: pine,
                        minHeight: 5,
                        stopIndicatorRadius: 0,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${c.paperStatus(p)} · $done/$total문제${done == 0 ? '' : ' · ${(shelfRatio(p) * 100).floor()}%'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: pine,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        Text(
                          done == 0
                              ? p.cardLabel
                              : '정답률 ${(100 * c.paperCorrect(p) / done).round()}% · 오답 ${wrong.length}개',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF536761),
                          ),
                        ),
                        if (!shelf.editing)
                          FilledButton(
                            onPressed: c.busy
                                ? null
                                : () => retry
                                      ? begin(
                                          wrong,
                                          label: '${p.title} 오답',
                                          mode: 'review',
                                        )
                                      : startPaperV2(p, restart: completed),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: Text(label),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget shelfResume(List<StudyPaper> papers) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Text(
          '이어서 공부하기',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      LayoutBuilder(
        builder: (_, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in papers)
                SizedBox(
                  width: papers.length == 1 ? box.maxWidth : box.maxWidth * .93,
                  child: Card(
                    color: pine,
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.only(right: p == papers.last ? 0 : 10),
                    child: InkWell(
                      onTap: c.busy ? null : () => startPaperV2(p),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.examName} · ${p.year}년',
                              style: const TextStyle(color: mint, fontSize: 13),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              p.subjectName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 12),
                            LinearProgressIndicator(
                              value: shelfRatio(p),
                              minHeight: 6,
                              color: mint,
                              backgroundColor: Colors.white24,
                              stopIndicatorRadius: 0,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${c.paperDone(p)}/${c.paperTotal(p)}문제 · ${(100 * shelfRatio(p)).floor()}%',
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ),
                                const Text(
                                  '이어 풀기',
                                  style: TextStyle(
                                    color: mint,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Icon(
                                  Icons.play_arrow_rounded,
                                  color: mint,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget shelfV2(List<StudyPaper> saved) {
    if (tab != 2) return const SizedBox.shrink();
    if (saved.isEmpty) {
      return ListView(
        controller: shelf.scroll,
        padding: const EdgeInsets.fromLTRB(24, 90, 24, 24),
        children: [
          const Icon(
            Icons.collections_bookmark_outlined,
            color: pine,
            size: 52,
          ),
          const SizedBox(height: 18),
          const Text(
            '아직 담아둔 시험지가 없어요',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
          ),
          const SizedBox(height: 8),
          const Text(
            '기출문제에서 북마크나 + 버튼을 눌러\n공부할 시험지를 담아보세요.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => updateView(() => tab = 1),
            child: const Text('기출문제 찾아보기'),
          ),
        ],
      );
    }
    final query = shelf.search.text.trim().toLowerCase();
    final sources = {
      for (final p in saved) sourceLabelV2(p.source),
      if (shelf.scope != '모든 시험' && shelf.scope != '내 시험') shelf.scope,
    };
    final scoped = saved
        .where(
          (p) =>
              (shelf.scope == '모든 시험' ||
                  (shelf.scope == '내 시험'
                      ? c.matchesMyExam(p.first)
                      : sourceLabelV2(p.source) == shelf.scope)) &&
              '${p.title} ${p.booklet} ${p.coverTitle}'.toLowerCase().contains(
                query,
              ),
        )
        .toList();
    final states = {for (final p in scoped) p: c.paperStatus(p)};
    final papers = scoped
        .where(
          (p) =>
              (shelf.status == '전체' || states[p] == shelf.status) &&
              (!shelf.hideDone || states[p] != '완료'),
        )
        .toList();
    final recent = <String, int>{};
    for (final a in c.attempts) {
      final id = c.bank.paperForQuestion[a['questionId']]?.id;
      if (id != null && a['at'] is int && a['at'] > (recent[id] ?? 0)) {
        recent[id] = a['at'] as int;
      }
    }
    int studied(StudyPaper p) {
      final opened = c.paperCheckpoint(p)?['updatedAt'] as int? ?? 0;
      final answered = recent[p.id] ?? 0;
      return answered > opened ? answered : opened;
    }

    final lastStudy = {for (final p in papers) p: studied(p)};
    final ratios = {
      if (shelf.sort == _ShelfSort.progress)
        for (final p in papers) p: shelfRatio(p),
    };
    final resume =
        papers
            .where((p) => states[p] == '풀이 중' && c.paperCheckpoint(p) != null)
            .toList()
          ..sort((a, b) => lastStudy[b]!.compareTo(lastStudy[a]!));
    papers.sort((a, b) {
      if (c.paperPinned(a) != c.paperPinned(b)) {
        return c.paperPinned(a) ? -1 : 1;
      }
      final order = switch (shelf.sort) {
        _ShelfSort.studied => lastStudy[b]!.compareTo(lastStudy[a]!),
        _ShelfSort.added => c.addedAt(b).compareTo(c.addedAt(a)),
        _ShelfSort.year => b.year.compareTo(a.year),
        _ShelfSort.progress => ratios[b]!.compareTo(ratios[a]!),
      };
      if (order != 0) return order;
      final added = c.addedAt(b).compareTo(c.addedAt(a));
      return added != 0 ? added : a.title.compareTo(b.title);
    });
    Widget chips(
      List<String> labels,
      String current,
      void Function(String) select, {
      bool counts = false,
    }) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final label in labels)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(
                  counts
                      ? '$label ${label == '전체' ? scoped.length : states.values.where((s) => s == label).length}'
                      : label,
                ),
                showCheckmark: false,
                selected: current == label,
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  fontSize: 13,
                  color: current == label ? Colors.white : pine,
                ),
                selectedColor: pine,
                onSelected: (_) => updateView(() => select(label)),
              ),
            ),
        ],
      ),
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final split = _twoPanes(context) && !shelf.editing && papers.isNotEmpty;
    final focus = split
        ? papers.firstWhere(
            (p) => p.id == tabletPaperId,
            orElse: () => papers.first,
          )
        : null;
    final list = LayoutBuilder(
      builder: (_, box) => CustomScrollView(
        key: const PageStorageKey("shelf"),
        controller: shelf.scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!shelf.editing) ...[
                    chips(
                      ['모든 시험', if (c.hasExam) '내 시험', ...sources],
                      shelf.scope,
                      (v) => shelf.scope = v,
                    ),
                    chips(['전체', '풀이 중', '미시작', '완료'], shelf.status, (v) {
                      shelf.status = v;
                      if (v == '완료') shelf.hideDone = false;
                    }, counts: true),
                    if (resume.isNotEmpty && query.isEmpty)
                      shelfResume(resume.take(5).toList()),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: PopupMenuButton<_ShelfSort>(
                              tooltip: '책장 정렬',
                              initialValue: shelf.sort,
                              onSelected: (v) =>
                                  updateView(() => shelf.sort = v),
                              itemBuilder: (_) => [
                                for (final sort in _ShelfSort.values)
                                  PopupMenuItem(
                                    value: sort,
                                    child: Text(sort.label),
                                  ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        shelf.sort.label,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.expand_more, size: 18),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: shelf.hideDone ? '완료 표시' : '완료 숨기기',
                          onPressed: () => updateView(() {
                            shelf.hideDone = !shelf.hideDone;
                            if (shelf.hideDone && shelf.status == '완료') {
                              shelf.status = '전체';
                            }
                          }),
                          icon: Icon(
                            shelf.hideDone
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: shelf.hideDone ? pine : Colors.black54,
                          ),
                        ),
                        IconButton(
                          tooltip: '책장 표지 보기',
                          onPressed: () => updateView(() => shelf.grid = true),
                          icon: Icon(
                            Icons.grid_view,
                            color: shelf.grid ? pine : Colors.black38,
                          ),
                        ),
                        IconButton(
                          tooltip: '책장 목록 보기',
                          onPressed: () => updateView(() => shelf.grid = false),
                          icon: Icon(
                            Icons.view_list_outlined,
                            color: shelf.grid ? Colors.black38 : pine,
                          ),
                        ),
                      ],
                    ),
                  ] else if (papers.isNotEmpty)
                    TextButton(
                      onPressed: () => updateView(() {
                        if (papers.every(
                          (p) => shelf.selected.contains(p.id),
                        )) {
                          shelf.selected.clear();
                        } else {
                          shelf.selected.addAll(papers.map((p) => p.id));
                        }
                      }),
                      child: Text(
                        papers.every((p) => shelf.selected.contains(p.id))
                            ? '선택 해제'
                            : '전체 선택',
                      ),
                    ),
                  if (papers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          const Text('조건에 맞는 시험지가 없어요'),
                          TextButton(
                            onPressed: () => updateView(shelf.reset),
                            child: const Text('필터 초기화'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            sliver: shelf.grid
                ? SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: switch (box.maxWidth /
                          scale.clamp(1, 2)) {
                        >= 740 => 6,
                        >= 580 => 5,
                        >= 370 => 4,
                        >= 280 => 3,
                        _ => 2,
                      },
                      mainAxisExtent: 144 + 20 * scale,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: papers.length,
                    itemBuilder: (_, i) {
                      final p = papers[i];
                      return compactCover(
                        p,
                        () => inspectShelf(p),
                        shelfMenu(p, cover: true),
                        '${c.paperDone(p)}/${c.paperTotal(p)}',
                        '${states[p]} · ${(shelfRatio(p) * 100).floor()}%',
                      );
                    },
                  )
                : SliverList.builder(
                    itemCount: papers.length,
                    itemBuilder: (_, i) =>
                        shelfRow(papers[i], focused: papers[i] == focus),
                  ),
          ),
        ],
      ),
    );
    if (focus == null) return list;
    return _TabletPair(
      left: list,
      right: Card(
        key: ValueKey(focus.id),
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: paperDetailBody(focus),
      ),
    );
  }
}
