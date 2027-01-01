part of 'main.dart';

enum _ReviewMode {
  today('오늘 복습'),
  wrong('오답'),
  unsure('헷갈림'),
  starred('즐겨찾기');

  const _ReviewMode(this.title);
  final String title;
}

enum _ReviewOrder {
  due('예정일순'),
  mistakes('자주 틀린순'),
  recent('최근 오답순'),
  oldest('오래 안 푼 순'),
  shuffle('무작위');

  const _ReviewOrder(this.title);
  final String title;
}

class _ReviewOptions {
  final search = TextEditingController();
  final scroll = ScrollController();
  bool searching = false, allExams = false, changedOnly = false;
  int day = 0, limit = 10, seed = Random().nextInt(1 << 30);
  String? subject, exam;
  _ReviewOrder order = _ReviewOrder.due;
  _ReviewMode mode = _ReviewMode.today;

  void top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void select(_ReviewMode next, {int offset = 0}) {
    mode = next;
    day = offset;
    subject = null;
  }

  void reset({bool all = false}) {
    select(_ReviewMode.today);
    exam = null;
    allExams = all;
    searching = false;
    search.clear();
    order = _ReviewOrder.due;
  }
}

// Build from the index and existing records only. Opening a set loads its text.
class _ReviewPlan {
  final StudyController c;
  final _ReviewOptions options;
  final List<String> dates;
  final Map<String, int> errors = {}, lastError = {};
  final Set<String> stars;
  final groups = {for (final mode in _ReviewMode.values) mode: <Question>[]};
  final week = List.generate(7, (_) => <Question>[]);
  final exams = <String>{};
  final subjectCounts = <String, int>{};
  late final List<Question> pool, batch;
  late final int count, overdue;
  bool hasProgress = false;
  String? nextDue;
  String? due(Question q) => c.progress[q.id]?['due'] as String?;
  String? last(Question q) => c.progress[q.id]?['lastStudied'] as String?;

  _ReviewPlan(this.c, this.options, DateTime now)
    : dates = [
        for (var i = 0; i < 7; i++)
          dayKey(DateTime(now.year, now.month, now.day + i)),
      ],
      stars = c.bookmarks.cast<String>().toSet() {
    final query = options.search.text.trim().toLowerCase();
    for (final a in c.attempts) {
      if (a['correct'] != false) continue;
      final id = a['questionId'] as String;
      errors[id] = (errors[id] ?? 0) + 1;
      final at = a['at'];
      if (at is int && at > (lastError[id] ?? 0)) lastError[id] = at;
    }
    for (final id in {...c.progress.keys, ...stars}) {
      errors[id] = c.progress[id]?['wrongCount'] ?? errors[id] ?? 0;
      final q = c.bank.byId[id];
      if (q == null || (options.changedOnly && !q.lawChanged)) continue;
      final exam = q.official
          ? examGroup(q.data['examType'] as String? ?? '')
          : '자체 예제';
      if (exam.isNotEmpty) exams.add(exam);
      if (options.exam != null
          ? exam != options.exam
          : !options.allExams && !c.matchesMyExam(q)) {
        continue;
      }
      if (query.isNotEmpty &&
          !q.matchesIndex(query) &&
          !'${q.label} ${c.bank.subjectName(q.subject)}'.toLowerCase().contains(
            query,
          )) {
        continue;
      }
      if (stars.contains(id)) groups[_ReviewMode.starred]!.add(q);
      final state = c.progress[id];
      if (state == null || !q.canPractice) continue;
      hasProgress = true;
      if (state['correct'] == false) {
        groups[_ReviewMode.wrong]!.add(q);
      } else if (state['correct'] == true &&
          const ['unsure', 'unknown'].contains(state['confidence'])) {
        groups[_ReviewMode.unsure]!.add(q);
      }
      final date = due(q)!;
      if (date.compareTo(dates.first) <= 0) {
        week[0].add(q);
      } else {
        if (nextDue == null || date.compareTo(nextDue!) < 0) nextDue = date;
        final index = dates.indexOf(date);
        if (index > 0) week[index].add(q);
      }
    }
    groups[_ReviewMode.today] = week.first;
    final base = options.mode == _ReviewMode.today
        ? week[options.day]
        : groups[options.mode]!;
    count = base.length;
    for (final q in base) {
      subjectCounts[q.subject] = (subjectCounts[q.subject] ?? 0) + 1;
    }
    pool = base
        .where((q) => options.subject == null || q.subject == options.subject)
        .toList();
    overdue = pool
        .where((q) => (due(q) ?? dates.first).compareTo(dates.first) < 0)
        .length;
    // Keep the list and the launched session in the same order across rebuilds.
    if (options.order == _ReviewOrder.shuffle) {
      pool.shuffle(Random(options.seed));
    } else {
      pool.sort((a, b) {
        final result = switch (options.order) {
          _ReviewOrder.mistakes => (errors[b.id] ?? 0).compareTo(
            errors[a.id] ?? 0,
          ),
          _ReviewOrder.recent => (lastError[b.id] ?? 0).compareTo(
            lastError[a.id] ?? 0,
          ),
          _ReviewOrder.oldest => (last(a) ?? '').compareTo(last(b) ?? ''),
          _ => (due(a) ?? '~').compareTo(due(b) ?? '~'),
        };
        return result != 0 ? result : a.id.compareTo(b.id);
      });
    }
    batch = options.limit == 0 ? pool : pool.take(options.limit).toList();
  }
}

extension _ReviewViews on _HomeState {
  Widget reviewSearchButton() => IconButton(
    tooltip: revisions.searching ? '검색 닫기' : '복습 검색',
    icon: Icon(revisions.searching ? Icons.close : Icons.search),
    onPressed: () => updateView(() {
      revisions.top();
      revisions.searching = !revisions.searching;
      if (!revisions.searching) revisions.search.clear();
    }),
  );

  Widget review() {
    if (tab != 3) return const SizedBox.shrink();
    final r = revisions;
    final plan = _ReviewPlan(c, r, DateTime.now());
    final today = r.mode == _ReviewMode.today;
    final myLevel = r.exam == null && !r.allExams && c.hasExam
        ? c.examTrack!['id']
        : null;
    final missing =
        r.search.text.trim().isEmpty &&
            (r.exam == null || r.exam == examGroup('hann')) &&
            (myLevel == null || isHannProfile(myLevel))
        ? c.missingHannPapers(c.bookmarks)
        : <String, List<int>>{};
    if (myLevel != null) missing.remove(myLevel == 'hann-basic' ? '심화' : '기본');
    if (r.subject != null) {
      if (r.subject != 'hann-basic-history') missing.remove('기본');
      if (r.subject != 'hann-history') missing.remove('심화');
    }
    final lost = missing.values.fold<int>(0, (n, v) => n + v.length);
    final recover = r.mode == _ReviewMode.starred && lost > 0;
    void choose(_ReviewMode mode, {int day = 0}) => updateView(() {
      r.select(mode, offset: day);
      r.top();
    });
    Widget chip(String text, bool active, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(right: 5),
      child: ChoiceChip(
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        labelPadding: const EdgeInsets.symmetric(horizontal: 7),
        selectedColor: pine,
        selected: active,
        label: Text(text),
        labelStyle: TextStyle(
          fontSize: 13,
          color: active ? Colors.white : pine,
          fontWeight: FontWeight.w600,
        ),
        onSelected: (_) => onTap(),
      ),
    );
    Widget strip(List<Widget> children) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: children),
    );
    final split = _twoPanes(context) && plan.pool.isNotEmpty;
    final focus = split
        ? plan.pool.firstWhere(
            (q) => q.id == tabletReviewId,
            orElse: () => plan.pool.first,
          )
        : null;
    final list = CustomScrollView(
      controller: r.scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (r.changedOnly ||
                    {
                      ...c.progress.keys,
                      ...c.bookmarks,
                    }.any((id) => c.bank.byId[id]?.lawChanged == true))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      label: const Text('법령·기준 변경만'),
                      selected: r.changedOnly,
                      onSelected: (v) => updateView(() {
                        r.changedOnly = v;
                        r.subject = null;
                      }),
                    ),
                  ),
                if (c.hasExam || plan.exams.length > 1 || r.exam != null)
                  strip([
                    if (c.hasExam)
                      chip(
                        '내 시험',
                        !r.allExams && r.exam == null,
                        () => updateView(() {
                          r.allExams = false;
                          r.exam = null;
                          r.subject = null;
                        }),
                      ),
                    chip(
                      '모든 시험',
                      (r.allExams || !c.hasExam) && r.exam == null,
                      () => updateView(() {
                        r.allExams = true;
                        r.exam = null;
                        r.subject = null;
                      }),
                    ),
                    for (final exam in plan.exams)
                      chip(
                        exam,
                        r.exam == exam,
                        () => updateView(() {
                          r.exam = exam;
                          r.subject = null;
                        }),
                      ),
                    if (c.hasExam && !r.allExams && r.exam == null)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          c.examTitle,
                          style: const TextStyle(fontSize: 13, color: pine),
                        ),
                      ),
                  ]),
                strip([
                  for (final mode in _ReviewMode.values)
                    chip(
                      mode == _ReviewMode.starred && lost > 0
                          ? '${mode.title} ${plan.groups[mode]!.length} · 미저장 $lost회분'
                          : '${mode.title} ${plan.groups[mode]!.length}',
                      r.mode == mode && r.day == 0,
                      () => choose(mode),
                    ),
                ]),
                if (plan.subjectCounts.length > 1 || r.subject != null)
                  strip([
                    chip(
                      '전체 ${plan.count}',
                      r.subject == null,
                      () => updateView(() => r.subject = null),
                    ),
                    for (final e in plan.subjectCounts.entries)
                      chip(
                        '${c.bank.subjectName(e.key)} ${e.value}',
                        r.subject == e.key,
                        () => updateView(() => r.subject = e.key),
                      ),
                  ]),
                const SizedBox(height: 10),
                if (recover) _HannRecovery(controller: c, missing: missing),
                if (plan.pool.isEmpty && !recover) emptyReview(plan),
                if (plan.pool.isNotEmpty) reviewStart(plan),
                if (today && plan.hasProgress)
                  reviewWeek(plan, (i) => choose(_ReviewMode.today, day: i)),
                if (plan.pool.isNotEmpty)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${plan.pool.length}문제',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      if (r.order == _ReviewOrder.shuffle)
                        IconButton(
                          tooltip: '다시 섞기',
                          onPressed: () => updateView(() => r.seed++),
                          icon: const Icon(Icons.shuffle_rounded, color: pine),
                        ),
                      Flexible(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: PopupMenuButton<_ReviewOrder>(
                            tooltip: '복습 정렬',
                            initialValue: r.order,
                            onSelected: (v) => updateView(() {
                              r.order = v;
                              if (v == _ReviewOrder.shuffle) r.seed++;
                            }),
                            itemBuilder: (_) => [
                              for (final order in _ReviewOrder.values)
                                PopupMenuItem(
                                  value: order,
                                  child: Text(order.title),
                                ),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      r.order.title,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: pine,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.expand_more,
                                    size: 19,
                                    color: pine,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.builder(
            itemCount: plan.pool.length,
            itemBuilder: (_, i) =>
                reviewRow(plan, plan.pool[i], focused: plan.pool[i] == focus),
          ),
        ),
      ],
    );
    if (focus == null) return list;
    return _TabletPair(
      left: list,
      right: KeyedSubtree(
        key: ValueKey(focus.id),
        child: _QuestionTextGate(
          bank: c.bank,
          questions: [focus],
          title: '문제 미리보기',
          builder: (_) => ListView(
            primary: false,
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '문제 미리보기',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    onPressed: c.busy
                        ? null
                        : () => begin([focus], label: '복습', mode: 'review'),
                    label: const Text('문제 풀기'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                focus.label,
                style: const TextStyle(
                  color: pine,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              panel(_questionStem(focus)),
              _AnswerChoices(
                question: focus,
                selected: null,
                keyPrefix: 'preview',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget reviewStart(_ReviewPlan plan) {
    final r = revisions;
    final minutes = c.reviewMinutes(plan.batch.length);
    final future = r.day != 0;
    final title = future
        ? '${plan.dates[r.day].substring(5).replaceAll('-', '/')} 미리 복습'
        : r.mode.title;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF177761), Color(0xFF084C43)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$title · ${plan.pool.length}문제',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 6),
          Text(switch (r.mode) {
            _ReviewMode.today =>
              future
                  ? '예정일 전에 풀면 다음 복습일이 다시 계산돼요.'
                  : '밀린 복습 ${plan.overdue} · 오늘 예정 ${plan.pool.length - plan.overdue}',
            _ReviewMode.wrong => '마지막 풀이에서 틀린 문제예요.',
            _ReviewMode.unsure => '맞혔지만 헷갈리거나 확신하지 못한 문제예요.',
            _ReviewMode.starred => '직접 북마크한 문제예요.',
          }, style: const TextStyle(color: mint, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final n in [5, 10, 20, 0])
                ChoiceChip(
                  showCheckmark: false,
                  selected: r.limit == n,
                  selectedColor: Colors.white,
                  backgroundColor: const Color(0xFF165B51),
                  side: const BorderSide(color: Colors.white54),
                  label: Text(n == 0 ? '전체' : '$n문제'),
                  labelStyle: TextStyle(
                    color: r.limit == n ? pine : Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => updateView(() => r.limit = n),
                ),
            ],
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: mint,
              foregroundColor: const Color(0xFF093F34),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: c.busy
                ? null
                : () => begin(plan.batch, label: title, mode: 'review'),
            label: Text(
              '${plan.batch.length}문제 ${future ? '미리 ' : ''}복습 시작${minutes == null ? '' : ' · 약 $minutes분'}',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget emptyReview(_ReviewPlan plan) {
    final r = revisions;
    final filtered = r.search.text.trim().isNotEmpty || r.subject != null;
    final fresh = !plan.hasProgress;
    final next = plan.nextDue;
    final (title, description) = filtered
        ? ('조건에 맞는 문제가 없어요', '검색어나 과목을 바꿔 보세요.')
        : switch (r.mode) {
            _ReviewMode.today =>
              r.day > 0
                  ? ('이날은 예정된 복습이 없어요', '다른 날짜를 선택해 보세요.')
                  : fresh
                  ? ('아직 복습할 문제가 없어요', '문제를 풀면 학습 결과에 따라 복습 일정이 자동으로 만들어져요.')
                  : (
                      '오늘 복습을 모두 마쳤어요!',
                      next == null
                          ? '새 문제에 도전해 보세요.'
                          : next == plan.dates[1]
                          ? '내일 복습 예정 ${plan.week[1].length}문제'
                          : '다음 복습일은 $next입니다.',
                    ),
            _ReviewMode.wrong => ('지금은 오답이 없어요', '다시 맞힌 문제는 이 목록에서 빠져요.'),
            _ReviewMode.unsure => ('헷갈린 문제가 없어요', '맞혔지만 확신하지 못한 문제가 여기에 모여요.'),
            _ReviewMode.starred => ('즐겨찾기가 비어 있어요', '문제 화면의 북마크를 눌러 저장하세요.'),
          };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            CircleAvatar(
              radius: 25,
              backgroundColor: const Color(0xFFE0F5EB),
              child: Icon(
                filtered
                    ? Icons.search_off
                    : r.mode == _ReviewMode.starred
                    ? Icons.bookmark_border
                    : fresh
                    ? Icons.auto_stories_outlined
                    : Icons.done_all_rounded,
                color: pine,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF52665F), height: 1.5),
            ),
            const SizedBox(height: 16),
            if (filtered)
              OutlinedButton(
                onPressed: () => updateView(() {
                  r.subject = null;
                  r.searching = false;
                  r.search.clear();
                }),
                child: const Text('필터 초기화'),
              )
            else
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (r.mode != _ReviewMode.wrong &&
                      plan.groups[_ReviewMode.wrong]!.isNotEmpty)
                    OutlinedButton(
                      onPressed: () =>
                          updateView(() => r.select(_ReviewMode.wrong)),
                      child: const Text('오답 풀기'),
                    ),
                  FilledButton(
                    onPressed: () => updateView(() => tab = 1),
                    child: Text(
                      fresh && c.progress.isEmpty ? '첫 문제 풀어보기' : '새 문제 풀기',
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget reviewWeek(_ReviewPlan plan, ValueChanged<int> select) {
    final now = DateTime.parse(plan.dates.first);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '7일 복습 일정',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (_, box) {
              final width = (box.maxWidth / 7).clamp(42.0, 110.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      SizedBox(
                        width: width,
                        child: Material(
                          color: i == revisions.day ? pine : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => select(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              child: Column(
                                children: [
                                  Text(
                                    i == 0
                                        ? '오늘'
                                        : i == 1
                                        ? '내일'
                                        : '${int.parse(plan.dates[i].substring(8))} ${'월화수목금토일'[(now.weekday - 1 + i) % 7]}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: i == revisions.day
                                          ? mint
                                          : Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    child: Text(
                                      '${plan.week[i].length}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: i == revisions.day
                                            ? Colors.white
                                            : pine,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget reviewRow(_ReviewPlan plan, Question q, {bool focused = false}) {
    final starred = plan.stars.contains(q.id);
    final mistakes = plan.errors[q.id] ?? 0;
    final last = plan.last(q);
    final wrong = c.progress[q.id]?['correct'] == false;
    final unsure =
        c.progress[q.id]?['correct'] == true &&
        const ['unsure', 'unknown'].contains(c.progress[q.id]?['confidence']);
    final (status, color) = wrong
        ? ('오답', const Color(0xFFAA3539))
        : unsure
        ? ('헷갈림', const Color(0xFFA15808))
        : starred && revisions.mode == _ReviewMode.starred
        ? ('즐겨찾기', const Color(0xFF2A589A))
        : ('복습', pine);
    void start() => begin([q], label: '복습', mode: 'review');
    return Card(
      color: focused ? const Color(0xffe2f6ee) : null,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: c.busy
            ? null
            : _twoPanes(context)
            ? () => updateView(() => tabletReviewId = q.id)
            : start,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          c.bank.subjectName(q.subject),
                          style: const TextStyle(
                            color: pine,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          mistakes > 0 && wrong ? '오답 $mistakes회' : status,
                          style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: starred ? '즐겨찾기 해제' : '즐겨찾기 추가',
                    onPressed: c.busy
                        ? null
                        : () => perform(() => c.star(q.id)),
                    icon: Icon(
                      starred ? Icons.bookmark : Icons.bookmark_outline,
                      color: starred ? const Color(0xFF2A589A) : pine,
                    ),
                  ),
                ],
              ),
              Text(
                q.preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                q.label,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if (last != null) '최근 $last',
                        if (!wrong && mistakes > 0) '오답 $mistakes회',
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: c.busy ? null : start,
                    child: Text(last == null ? '문제 풀기' : '다시 풀기'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
