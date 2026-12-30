part of 'main.dart';

extension _HomeLibraryViews on _HomeState {
  String get backupLabelV2 {
    if (c.lastBackupAt == null) return '아직 만든 백업 파일이 없어요';
    final at = DateTime.fromMillisecondsSinceEpoch(c.lastBackupAt!);
    return '마지막 백업 파일 생성 · ${dayKey(at)} ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  }

  Future<void> chooseExamV2() async {
    if (c.bank.tracks.isEmpty) return;
    final choice = await showModalBottomSheet<_ExamChoice>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExamSetupSheet(controller: c),
    );
    if (choice == null || !mounted) return;
    await perform(() async {
      await c.configureExam(choice.trackId, choice.sources);
      if (!mounted) return;
      updateView(() {
        libraryMine = true;
        reviewMine = true;
        libraryProgram =
            c.examTrack?['programId'] as String? ?? 'civil-service';
        subject = null;
        year = null;
        exam = null;
        query = '';
        librarySearch.clear();
      });
    });
  }

  Widget profileCardV2() => panel(
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const CircleAvatar(
        backgroundColor: Color(0xFFE5EFE7),
        child: Icon(Icons.flag_outlined, color: pine),
      ),
      title: Text(
        c.examTitle,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(
          c.examConfigured
              ? '내 시험 기출부터 모아볼 수 있어요'
              : '직렬과 시행처를 고르면 맞는 자료부터 보여드려요',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: c.busy ? null : chooseExamV2,
    ),
  );

  Widget summaryPanelV2() {
    final correct = c.attempts.where((a) => a['correct'] == true).length;
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '쌓아온 공부',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('학습 기록')),
                      body: stats(),
                    ),
                  ),
                ),
                child: const Text('자세히'),
              ),
            ],
          ),
          Text(
            '${c.progress.length}문제 학습 · ${c.attempts.isEmpty ? '정답률 집계 전' : '정답률 ${(correct * 100 / c.attempts.length).round()}%'}',
          ),
          const SizedBox(height: 8),
          Text(
            '내 책장 ${c.savedPapers.length}권 · 오답 ${wrong.length}문제',
            style: const TextStyle(color: pine),
          ),
        ],
      ),
    );
  }

  Widget sectionV2(
    String title, {
    String? action,
    VoidCallback? onTap,
  }) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        if (action != null) TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );

  Widget dashboardV2() {
    final today = c.attempts
        .where((a) => a['day'] == dayKey(DateTime.now()))
        .map((a) => a['questionId'])
        .toSet()
        .length;
    final goal = c.state['settings']['dailyGoal'] as int;
    final review = c.dueQuestions(myExamOnly: c.examConfigured);
    final batch = review.take(goal).toList();
    final minutes = c.reviewMinutes(batch.length);
    final current = c.session;
    final resume = current != null && c.canResume;
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    void library() => updateView(() => tab = 1);
    Widget shortcut(
      IconData icon,
      Color background,
      Color foreground,
      String title,
      String hint,
      VoidCallback? action,
    ) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: background,
                    child: Icon(icon, color: foreground, size: 23),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF62766F),
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                hint,
                style: const TextStyle(fontSize: 13, color: Color(0xFF52665F)),
              ),
            ],
          ),
        ),
      ),
    );
    final examTile = shortcut(
      Icons.flag_rounded,
      const Color(0xFFFFEED5),
      const Color(0xFF995100),
      c.examTitle,
      c.examConfigured ? '시험 변경' : '직렬과 시행처 선택',
      c.busy ? null : chooseExamV2,
    );
    final mockTile = shortcut(
      Icons.timer_outlined,
      const Color(0xFFE8E8FE),
      const Color(0xFF4943AC),
      '실전 모의고사',
      '공인중개사·한능검',
      () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => MockLobby(controller: c)),
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF177761), Color(0xFF084C43)],
            ),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          today >= goal ? '오늘 목표 달성' : '오늘의 학습 목표',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: mint,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '$today',
                                style: const TextStyle(
                                  fontSize: 40,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              TextSpan(text: ' / $goal 문제'),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                          semanticsLabel: '목표 $goal문제 중 $today문제 풀이',
                        ),
                      ],
                    ),
                  ),
                  if (!large) const StudyMark(size: 86),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (today / goal).clamp(0, 1),
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
                color: mint,
                backgroundColor: Colors.white24,
                stopIndicatorRadius: 0,
              ),
              const SizedBox(height: 18),
              if (current != null) ...[
                Text(
                  current['label'] as String? ?? '지난 문제 풀이',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  resume
                      ? '${(current['answers'] as Map).length}/${current['ids'].length}문제 풀이 · ${current['index'] + 1}번 문항'
                      : '자료가 변경됐어요. 시험지에서 새로 시작해 주세요.',
                  style: const TextStyle(color: Color(0xFFDBF5E9), height: 1.5),
                ),
                const SizedBox(height: 14),
              ],
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: mint,
                  foregroundColor: const Color(0xFF093F34),
                ),
                onPressed: c.busy
                    ? null
                    : resume
                    ? openReader
                    : library,
                icon: Icon(
                  resume
                      ? Icons.play_arrow_rounded
                      : Icons.manage_search_rounded,
                ),
                label: Text(resume ? '이어 풀기' : '문제 고르기'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (large || MediaQuery.sizeOf(context).width < 350)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [examTile, mockTile],
          )
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(child: examTile),
                Expanded(child: mockTile),
              ],
            ),
          ),
        sectionV2(
          '오늘의 복습',
          action: '전체 보기',
          onTap: () => updateView(() {
            reviewFilter = 'due';
            tab = 3;
          }),
        ),
        if (review.isEmpty)
          panel(
            const Row(
              children: [
                CircleAvatar(
                  backgroundColor: Color(0xFFDAF7E8),
                  child: Icon(Icons.done_all_rounded, color: pine),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '오늘은 밀린 복습이 없어요',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        '복습할 문제가 생기면 여기에 표시돼요.',
                        style: TextStyle(
                          color: Color(0xFF52665F),
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '오늘 복습 ${review.length}문제',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${batch.length}문제부터 가볍게${minutes == null ? '' : ' · 예상 약 $minutes분'}',
                  style: const TextStyle(height: 1.7),
                ),
                if (minutes == null)
                  const Text(
                    '풀이 시간이 쌓이면 나에게 맞는 예상 시간을 알려드려요.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.black54,
                      height: 1.6,
                    ),
                  ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: c.busy || batch.isEmpty
                      ? null
                      : () => begin(batch, label: '오늘 복습', mode: 'review'),
                  child: const Text('오늘 복습 시작'),
                ),
              ],
            ),
          ),
        sectionV2(
          '최근 학습자료',
          action: '내 책장',
          onTap: () => updateView(() => tab = 2),
        ),
        if (c.recentPapers.isEmpty)
          panel(
            const Text(
              '아직 학습한 시험지가 없어요. 자료실에서 첫 기출을 골라보세요.',
              style: TextStyle(height: 1.7),
            ),
          ),
        ...c.recentPapers.take(3).map(paperRowV2),
        const SizedBox(height: 8),
        if (resume)
          FilledButton.icon(
            onPressed: library,
            icon: const Icon(Icons.manage_search),
            label: const Text('문제 고르기'),
          ),
        const SizedBox(height: 18),
        const Text(
          '문제·해설·포함된 도면은 오프라인에서도 열 수 있어요. 공식 원본 링크에는 인터넷이 필요합니다.',
          style: TextStyle(color: Colors.black54, fontSize: 12, height: 1.7),
        ),
      ],
    );
  }

  List<StudyPaper> get libraryPapersV2 => c.bank.papers
      .where(
        (paper) =>
            (libraryProgram == 'all' || paper.program == libraryProgram) &&
            (!libraryMine || c.matchesMyExam(paper.first)) &&
            (subject == null || paper.subject == subject) &&
            (year == null || paper.year == year) &&
            (exam == null || paper.source == exam) &&
            (query.isEmpty ||
                '${paper.title} ${paper.booklet}'.toLowerCase().contains(
                  query.toLowerCase(),
                )),
      )
      .toList();

  Future<void> libraryFiltersV2() async {
    var nextSubject = subject;
    var nextYear = year;
    var nextExam = exam;
    final pool = c.bank.papers
        .where(
          (p) =>
              (libraryProgram == 'all' || p.program == libraryProgram) &&
              (!libraryMine || c.matchesMyExam(p.first)),
        )
        .toList();
    final subjects = pool.map((p) => p.subject).toSet().toList();
    final years = pool.map((p) => p.year).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final sources = pool.map((p) => p.source).toSet().toList();
    if (!subjects.contains(nextSubject)) nextSubject = null;
    if (!years.contains(nextYear)) nextYear = null;
    if (!sources.contains(nextExam)) nextExam = null;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, change) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '시험지 필터',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  initialValue: nextSubject ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '과목'),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('전체 과목')),
                    ...subjects.map(
                      (id) => DropdownMenuItem(
                        value: id,
                        child: Text(c.bank.subjectName(id)),
                      ),
                    ),
                  ],
                  onChanged: (v) =>
                      change(() => nextSubject = v == '' ? null : v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: nextYear ?? 0,
                  decoration: const InputDecoration(labelText: '출제 연도'),
                  items: [
                    const DropdownMenuItem(value: 0, child: Text('전체 연도')),
                    ...years.map(
                      (y) => DropdownMenuItem(value: y, child: Text('$y년')),
                    ),
                  ],
                  onChanged: (v) => change(() => nextYear = v == 0 ? null : v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: nextExam ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '시행처'),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('전체 시행처')),
                    ...sources.map(
                      (id) => DropdownMenuItem(
                        value: id,
                        child: Text(sourceLabelV2(id)),
                      ),
                    ),
                  ],
                  onChanged: (v) => change(() => nextExam = v == '' ? null : v),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () {
                    updateView(() {
                      subject = nextSubject;
                      year = nextYear;
                      exam = nextExam;
                    });
                    Navigator.pop(sheet);
                  },
                  child: const Text('필터 적용'),
                ),
                TextButton(
                  onPressed: () {
                    updateView(() {
                      subject = null;
                      year = null;
                      exam = null;
                    });
                    Navigator.pop(sheet);
                  },
                  child: const Text('필터 초기화'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget libraryV2() {
    final papers = libraryPapersV2;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep room for two title lines, subject, year and save action.
        final columns = switch (constraints.maxWidth) {
          >= 650 => 3,
          < 360 => 1,
          _ => 2,
        };
        final width =
            (constraints.maxWidth - 40 - 14 * (columns - 1)) / columns;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '필요한 기출을 내 책장에 담아보세요.',
                      style: TextStyle(color: Colors.black54, height: 1.6),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final program in {
                          'all': '전체',
                          'civil-service': '공무원',
                          'hann': '한능검',
                          'realtor': '공인중개사',
                        }.entries)
                          ChoiceChip(
                            label: Text(program.value),
                            selected: libraryProgram == program.key,
                            onSelected: (_) => updateView(() {
                              libraryProgram = program.key;
                              subject = null;
                              year = null;
                              exam = null;
                              query = '';
                              librarySearch.clear();
                              if (program.key !=
                                  (c.examTrack?['programId'] ??
                                      'civil-service')) {
                                libraryMine = false;
                              }
                            }),
                          ),
                      ],
                    ),
                    if (libraryProgram == 'all' ||
                        libraryProgram == 'civil-service')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: const Icon(Icons.menu_book_outlined),
                          label: const Text('공식 문제지와 함께 보는 기출 해설집'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const ExamGuides(),
                            ),
                          ),
                        ),
                      ),
                    if (c.examConfigured)
                      FilterChip(
                        label: Text('내 시험 · ${c.examTitle}'),
                        selected: libraryMine,
                        onSelected: (v) => updateView(() {
                          libraryMine = v;
                          subject = null;
                          year = null;
                          exam = null;
                        }),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: librarySearch,
                      decoration: const InputDecoration(
                        hintText: '시험명·과목 검색',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => updateView(() => query = v.trim()),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '총 ${papers.length}권 · ${papers.fold<int>(0, (n, p) => n + p.questions.length)}문항',
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: libraryFiltersV2,
                          icon: const Icon(Icons.tune, size: 18),
                          label: Text(
                            subject != null || year != null || exam != null
                                ? '필터 적용 중'
                                : '필터',
                          ),
                        ),
                      ],
                    ),
                    if (papers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Text(
                          '조건에 맞는 수록 시험지가 없어요. 필터나 내 시험 범위를 바꿔보세요.',
                          style: TextStyle(height: 1.8),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final paper = papers[index];
                  return _PaperTile(
                    paper: paper,
                    controller: c,
                    onOpen: () => paperDetailsV2(paper),
                    onSave: () => togglePaperV2(paper),
                  );
                }, childCount: papers.length),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 12,
                  mainAxisExtent: width / _PaperCover.ratio + 130 * scale,
                ),
              ),
            ),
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
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('문항별 검색')),
                            body: StatefulBuilder(
                              builder: (context, update) => ListenableBuilder(
                                listenable: Listenable.merge([c, textSearch]),
                                builder: (context, _) =>
                                    practice(update: update),
                              ),
                            ),
                          ),
                        ),
                      ),
                      child: const Text('예제·즐겨찾기 문항으로 찾아보기'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> togglePaperV2(StudyPaper paper) async {
    final saved = c.paperSaved(paper);
    await perform(() => c.savePaper(paper, !saved));
    if (mounted && c.paperSaved(paper) != saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved ? '책장에서 제외했어요. 풀이 기록은 그대로 남아 있어요.' : '내 책장에 담았어요.',
          ),
        ),
      );
    }
  }

  Future<void> startPaperV2(StudyPaper paper, {bool restart = false}) async {
    if (c.busy) return;
    if (restart) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('처음부터 다시 풀까요?'),
          content: const Text('이 시험지의 이어 풀기 위치가 바뀝니다. 기존 풀이 기록과 오답은 유지됩니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('다시 풀기'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await perform(() async {
      await c.openPaper(paper, restart: restart);
      if (mounted) openReader();
    });
  }

  Future<void> paperDetailsV2(StudyPaper paper) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              paper.title,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '공식 기출 · 책형 ${paper.booklet} · ${paper.coverageLabel}',
              style: const TextStyle(color: Colors.black54, height: 1.7),
            ),
            const SizedBox(height: 16),
            Text(
              '${c.paperStatus(paper)} · ${c.paperDone(paper)}/${c.paperTotal(paper)}문제 풀이 · 오답 ${c.paperWrong(paper)}개',
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: c.busy
                  ? null
                  : () {
                      Navigator.pop(sheet);
                      startPaperV2(paper);
                    },
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                c.paperCheckpoint(paper) == null ? '학습 시작' : '이 시험지 이어 풀기',
              ),
            ),
            OutlinedButton.icon(
              onPressed: c.busy
                  ? null
                  : () {
                      Navigator.pop(sheet);
                      togglePaperV2(paper);
                    },
              icon: Icon(
                c.paperSaved(paper)
                    ? Icons.bookmark_remove_outlined
                    : Icons.bookmark_add_outlined,
              ),
              label: Text(c.paperSaved(paper) ? '내 책장에서 제외' : '내 책장에 담기'),
            ),
            if (c.paperDone(paper) > 0)
              TextButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  startPaperV2(paper, restart: true);
                },
                child: const Text('처음부터 다시 풀기'),
              ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => perform(
                    () => openSource(paper.first.data['sourceUrl'] as String?),
                  ),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('공식 문제 원본'),
                ),
                TextButton(
                  onPressed: () => perform(
                    () => openSource(
                      paper.first.data['answerSourceUrl'] as String?,
                    ),
                  ),
                  child: const Text('공식 최종정답'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget paperRowV2(StudyPaper paper) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => paperDetailsV2(paper),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 78,
              child: _PaperCover(paper: paper, compact: true),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    paper.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${c.paperStatus(paper)} · ${c.paperDone(paper)}/${c.paperTotal(paper)}문제',
                    style: const TextStyle(fontSize: 13, color: pine),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: c.paperTotal(paper) == 0
                        ? 0
                        : c.paperDone(paper) / c.paperTotal(paper),
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '오답 ${c.paperWrong(paper)}개${c.paperDone(paper) == 0 ? '' : ' · 정답률 ${(c.paperCorrect(paper) * 100 / c.paperDone(paper)).round()}%'}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget shelfV2() {
    final all = c.savedPapers;
    final papers = all
        .where((p) => shelfFilter == 'all' || c.paperStatus(p) == shelfFilter)
        .toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        heading(
          'MY BOOKSHELF',
          '내 공부가 쌓이는 책장',
          '담아둔 시험지를 이어서 풀어보세요. 내 시험을 바꿔도 책장과 풀이 기록은 유지됩니다.',
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final filter in {
              'all': '전체 ${all.length}',
              '미시작': '미시작',
              '풀이 중': '풀이 중',
              '완료': '완료',
            }.entries)
              ChoiceChip(
                label: Text(filter.value),
                selected: shelfFilter == filter.key,
                onSelected: (_) => updateView(() => shelfFilter = filter.key),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (papers.isEmpty)
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.collections_bookmark_outlined,
                  color: pine,
                  size: 48,
                ),
                const SizedBox(height: 14),
                Text(
                  all.isEmpty ? '첫 시험지를 책장에 담아보세요' : '이 상태의 시험지가 아직 없어요',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  '시험지의 + 버튼을 누르면 여기에 모여요.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => updateView(() => tab = 1),
                  child: const Text('자료실에서 찾아보기'),
                ),
              ],
            ),
          ),
        ...papers.map(paperRowV2),
      ],
    );
  }
}

String sourceLabelV2(String source) =>
    const {
      'national': '국가직',
      'local': '지방직',
      'regional9': '지역인재 9급',
      'national7': '국가직 7급',
      'psat5': '국가직 5급 1차',
      'psat7': '국가직 7급 1차',
      'local7': '지방직 7급',
      'hann': '한국사능력검정',
      'realtor-stage1': '공인중개사 1차',
      'realtor-stage2': '공인중개사 2차',
    }[source] ??
    source;

class _PaperCover extends StatelessWidget {
  static const ratio = .8;
  const _PaperCover({
    required this.paper,
    this.compact = false,
    this.onSave,
    this.saved = false,
  });
  final StudyPaper paper;
  final bool compact;
  final VoidCallback? onSave;
  final bool saved;
  @override
  Widget build(BuildContext context) {
    final color = paper.source == 'national'
        ? pine
        : paper.source == 'local'
        ? const Color(0xFF90552A)
        : paper.source == 'hann'
        ? const Color(0xFF20616D)
        : const Color(0xFF71609A);
    return AspectRatio(
      aspectRatio: compact ? .9 : ratio,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(compact ? 8 : 14),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: compact ? 5 : 9,
              child: Container(color: Colors.black.withValues(alpha: .12)),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? 10 : 17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    paper.coverTitle,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.15),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 13 : 22,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  if (!compact) const SizedBox(height: 10),
                  if (!compact)
                    Text(
                      paper.subjectName,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.15),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .9),
                        fontSize: compact ? 10 : 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const Spacer(),
                  Text(
                    '${paper.year}',
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.15),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .8),
                      fontSize: compact ? 12 : 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (onSave != null)
              Positioned(
                right: 8,
                bottom: 8,
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: color,
                    minimumSize: const Size(44, 44),
                  ),
                  tooltip: saved ? '책장 담기 취소' : '책장에 담기',
                  onPressed: onSave,
                  icon: Icon(saved ? Icons.check : Icons.add),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PaperTile extends StatelessWidget {
  const _PaperTile({
    required this.paper,
    required this.controller,
    required this.onOpen,
    required this.onSave,
  });
  final StudyPaper paper;
  final StudyController controller;
  final VoidCallback onOpen, onSave;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onOpen,
    borderRadius: BorderRadius.circular(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PaperCover(
          paper: paper,
          saved: controller.paperSaved(paper),
          onSave: controller.busy ? null : onSave,
        ),
        const SizedBox(height: 10),
        Text(
          paper.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${paper.coverageLabel} · 책형 ${paper.booklet}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
        const SizedBox(height: 5),
        Text(
          '${controller.paperStatus(paper)} · ${controller.paperDone(paper)}/${controller.paperTotal(paper)}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: pine,
          ),
        ),
      ],
    ),
  );
}

class _ExamChoice {
  _ExamChoice(this.trackId, this.sources);
  final String trackId;
  final List<String> sources;
}

class _ReportDraft {
  _ReportDraft(this.action, this.category, this.comment);
  final String action, category, comment;
}

class _QuestionReportDialog extends StatefulWidget {
  const _QuestionReportDialog({required this.label});
  final String label;
  @override
  State<_QuestionReportDialog> createState() => _QuestionReportState();
}

class _QuestionReportState extends State<_QuestionReportDialog> {
  final comment = TextEditingController();
  String category = '원문·그림';
  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  void finish(String action) => Navigator.pop(
    context,
    _ReportDraft(action, category, comment.text.trim()),
  );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('문항 오류 제보'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: const TextStyle(fontSize: 13, height: 1.6)),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '확인할 내용'),
          items: [
            '원문·그림',
            '정답',
            '해설',
            '기타',
          ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) => setState(() => category = v!),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: comment,
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
          decoration: const InputDecoration(labelText: '어떤 부분을 확인하면 될까요?'),
        ),
        const Text(
          '문제 번호와 출처를 함께 복사하거나 원하는 앱으로 공유합니다. 개발자에게 자동 전송되지는 않습니다.',
          style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.6),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      TextButton(onPressed: () => finish('copy'), child: const Text('내용 복사')),
      FilledButton(
        onPressed: () => finish('share'),
        child: const Text('공유 앱 선택'),
      ),
    ],
  );
}

class _ExamSetupSheet extends StatefulWidget {
  const _ExamSetupSheet({required this.controller});
  final StudyController controller;
  @override
  State<_ExamSetupSheet> createState() => _ExamSetupState();
}

class _ExamSetupState extends State<_ExamSetupSheet> {
  late String trackId;
  late Set<String> sources;
  final Map<String, String> draftTracks = {};
  final Map<String, Set<String>> draftSources = {};
  List<Map<String, dynamic>> get tracks => widget.controller.bank.tracks;
  Map<String, dynamic> get track =>
      tracks.firstWhere((t) => t['id'] == trackId);
  String groupOf(Map<String, dynamic> item) {
    if (item['programId'] == 'realtor') return 'realtor';
    if (const ['국가직 5급', '국가직 7급', '8급', '9급'].contains(item['grade'])) {
      return 'civil-service';
    }
    return item['grade'] as String;
  }

  String gradeKey(String grade) => 'civil-service:$grade';
  void selectTrack(String id) {
    draftSources[trackId] = sources.toSet();
    trackId = id;
    draftTracks[groupOf(track)] = id;
    if (groupOf(track) == 'civil-service') {
      draftTracks[gradeKey(track['grade'] as String)] = id;
    }
    sources = (draftSources[id] ?? allowed.toSet())
        .where(allowed.contains)
        .toSet();
  }

  List<String> get allowed => track['source'] is String
      ? [track['source'] as String]
      : ['national', 'local'];
  @override
  void initState() {
    super.initState();
    trackId =
        widget.controller.examTrack?['id'] as String? ??
        tracks.first['id'] as String;
    sources =
        ((widget.controller.state['settings']['mobileExamSources'] as List?) ??
                allowed)
            .cast<String>()
            .where(allowed.contains)
            .toSet();
    if (sources.isEmpty) sources = allowed.toSet();
    draftTracks[groupOf(track)] = trackId;
    if (groupOf(track) == 'civil-service') {
      draftTracks[gradeKey(track['grade'] as String)] = trackId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final grade = track['grade'] as String;
    final group = groupOf(track);
    final ids = {
      ...(track['subjectIds'] as List).cast<String>(),
      if (grade == '9급') 'history',
    };
    final included = widget.controller.bank.papers
        .where((p) => ids.contains(p.subject) && sources.contains(p.source))
        .toList();
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '내 시험 설정',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              '내가 준비하는 시험의 자료부터 보여드려요.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 22),
            const Text('시험 구분', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: tracks
                  .map(groupOf)
                  .toSet()
                  .map(
                    (g) => ChoiceChip(
                      label: Text(switch (g) {
                        'civil-service' => '공무원',
                        '한능검' => '한국사능력검정시험',
                        'realtor' => '공인중개사',
                        _ => g,
                      }),
                      selected: g == group,
                      onSelected: (selected) {
                        if (!selected) return;
                        setState(() {
                          selectTrack(
                            draftTracks[g] ??
                                tracks.firstWhere((t) => groupOf(t) == g)['id']
                                    as String,
                          );
                        });
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 14),
            if (group == 'civil-service') ...[
              const Text('급수', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ['국가직 5급', '국가직 7급', '8급', '9급']
                    .where((g) => tracks.any((t) => t['grade'] == g))
                    .map(
                      (g) => ChoiceChip(
                        label: Text(g.replaceFirst('국가직 ', '')),
                        selected: g == grade,
                        onSelected: (selected) {
                          if (!selected) return;
                          final choices = tracks.where((t) => t['grade'] == g);
                          final sameJob = choices.where(
                            (t) => t['name'] == track['name'],
                          );
                          setState(
                            () => selectTrack(
                              draftTracks[gradeKey(g)] ??
                                  (sameJob.isNotEmpty
                                          ? sameJob.first
                                          : choices.first)['id']
                                      as String,
                            ),
                          );
                        },
                      ),
                    )
                    .toList(),
              ),
              if (grade == '국가직 7급') ...[
                const SizedBox(height: 8),
                const Text(
                  '7급은 현재 국가직 자료를 제공합니다.',
                  style: TextStyle(color: Colors.black54),
                ),
              ],
              const SizedBox(height: 14),
            ],
            if (group == 'realtor') ...[
              const Text(
                '시험 차수',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tracks
                    .where((t) => groupOf(t) == group)
                    .map(
                      (t) => ChoiceChip(
                        label: Text(t['grade'] as String),
                        selected: t['id'] == trackId,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => selectTrack(t['id'] as String));
                          }
                        },
                      ),
                    )
                    .toList(),
              ),
            ] else
              DropdownButtonFormField<String>(
                key: ValueKey(grade),
                menuMaxHeight: 300,
                borderRadius: BorderRadius.circular(14),
                initialValue: trackId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: group == 'civil-service' ? '직렬' : '과정',
                ),
                items: tracks
                    .where((t) => t['grade'] == grade)
                    .map(
                      (t) => DropdownMenuItem(
                        value: t['id'] as String,
                        child: Text(t['name'] as String),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => selectTrack(value!)),
              ),
            if (group != 'realtor') ...[
              const SizedBox(height: 18),
              const Text('시행처', style: TextStyle(fontWeight: FontWeight.w700)),
              Wrap(
                spacing: 8,
                children: allowed
                    .map(
                      (s) => FilterChip(
                        label: Text(sourceLabelV2(s)),
                        selected: sources.contains(s),
                        onSelected: (selected) => setState(() {
                          selected ? sources.add(s) : sources.remove(s);
                        }),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              '현재 수록 ${included.length}권 · ${included.fold<int>(0, (n, p) => n + p.questions.length)}문항',
              style: const TextStyle(color: pine, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '실제 수록된 자료를 기준으로 표시합니다. 과거 시험의 한국사 기출도 함께 볼 수 있어요. 내 시험을 바꿔도 기존 책장과 학습 기록은 남아 있습니다.',
              style: TextStyle(
                fontSize: 13,
                height: 1.7,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: sources.isEmpty || included.isEmpty
                  ? null
                  : () => Navigator.pop(
                      context,
                      _ExamChoice(trackId, sources.toList()),
                    ),
              child: const Text('내 시험 저장'),
            ),
          ],
        ),
      ),
    );
  }
}
