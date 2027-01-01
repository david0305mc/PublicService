part of 'main.dart';

String _mockClock(int ms) {
  final seconds = (ms / 1000).ceil();
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

// Explicit ListView padding replaces Flutter's automatic system insets.
EdgeInsets _mockListPadding(BuildContext context) =>
    const EdgeInsets.all(20) + MediaQuery.paddingOf(context).copyWith(top: 0);

class MockLobby extends StatelessWidget {
  const MockLobby({super.key, required this.controller});
  final StudyController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final current = c.activeMock;
      final offered = c.offeredMocks;
      final mixed = c.mixedExams;
      final canSkipHistory = offered.any((m) => m.withoutHistory != null);
      final papers = [
        for (final m in offered) c.skipsHistory ? m.withoutHistory ?? m : m,
      ];
      final draws = {for (final p in papers) p: c.fixedDraw(p)};
      Future<void> launch(Future<void> Function() start) async {
        try {
          await start();
          if (context.mounted) {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => TimedExamScreen(controller: c),
              ),
            );
          }
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(_failure(error, '시작하지 못했습니다. 저장 상태를 확인해 주세요.')),
              ),
            );
          }
        }
      }

      return Scaffold(
        appBar: AppBar(
          title: const Text('실전 모의고사'),
          actions: [
            TextButton(
              onPressed: current != null
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => UniformPractice(controller: c),
                      ),
                    ),
              child: const Text('경찰·소방'),
            ),
          ],
        ),
        body: ListView(
          padding: _mockListPadding(context),
          children: [
            const Text(
              '답은 제출 후 한 번에 채점합니다. 앱을 나가도 시간이 흐르며, 일시정지를 누르면 멈춥니다.',
              style: TextStyle(height: 1.6),
            ),
            Text(
              c.statusEnabled(StatusOption.exclude)
                  ? '전원 정답·모든 선택지 인정·채점 제외 문항은 같은 과목과 배점으로 대체합니다.'
                  : '정답 없는 문항은 항상 제외합니다. 랜덤 시험은 전원 정답·모든 선택지 인정 문항도 제외합니다.',
            ),
            const SizedBox(height: 16),
            if (current != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(current['title'] as String),
                      Text(
                        c.validMock
                            ? '저장된 답안 ${current['answers'].length}개'
                            : c.missingHannRounds(current).isNotEmpty
                            ? '문제지를 다시 추가하면 저장된 답안으로 이어 풀 수 있어요.'
                            : '문항 버전이 변경되었습니다. 원래 기록은 이 기기에 남습니다.',
                      ),
                      if (!c.validMock)
                        _RestoreHann(controller: c, run: current),
                      FilledButton(
                        onPressed: c.busy || !c.validMock
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      TimedExamScreen(controller: c),
                                ),
                              ),
                        child: const Text('모의고사 이어 풀기'),
                      ),
                      TextButton(
                        onPressed: c.busy
                            ? null
                            : () async {
                                try {
                                  await c.archiveMock();
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          '답안을 보관하지 못했습니다. 다시 시도해 주세요.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                        child: const Text('채점하지 않고 답안 보관'),
                      ),
                    ],
                  ),
                ),
              ),
            if (papers.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  '${c.examTitle} 모의고사는 아직 없어요. 진행 중이거나 지난 답안은 그대로 볼 수 있어요.',
                  style: const TextStyle(height: 1.6),
                ),
              ),
            if (!c.hasExam)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  '9급 공무원 모의고사는 홈에서 내 시험을 고르면 직렬에 맞게 나와요.',
                  style: TextStyle(height: 1.6),
                ),
              ),
            if (canSkipHistory)
              Card(
                child: SwitchListTile(
                  value: c.skipsHistory,
                  onChanged: c.busy
                      ? null
                      : (value) async {
                          try {
                            await c.setSkipsHistory(value);
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('설정을 저장하지 못했습니다. 다시 시도해 주세요.'),
                                ),
                              );
                            }
                          }
                        },
                  title: const Text('한국사 빼고 풀기'),
                  subtitle: const Text(
                    '2027년 시험부터 한국사는 한능검 3급 이상으로 대신해요. 시간도 20분 줄어듭니다.',
                  ),
                ),
              ),
            if (c.examTrack?['programId'] == 'hann') _HannEntry(controller: c),
            if (!c.hasExam ||
                c.examCategory == ExamCategory.certificate ||
                c.drivingRuns.isNotEmpty)
              Card(
                child: ListTile(
                  title: const Text('운전면허 모의고사'),
                  subtitle: Text(
                    c.drivingRuns.any((r) => r['finishedAt'] == null)
                        ? '진행 중인 연습이 있어요'
                        : '한국어 문제은행 · 40문항 · 40분',
                  ),
                  leading: const Icon(Icons.directions_car_outlined),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => DrivingMockLobby(controller: c),
                    ),
                  ),
                ),
              ),
            if (mixed.isNotEmpty)
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.shuffle),
                  title: const Text('랜덤 모의고사'),
                  subtitle: const Text('여러 연도·회차의 문제를 과목별로 섞어요.'),
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        '가장 최근 회차의 시간을 적용해요. 기사·기능사는 자체 제작한 실전 예상문제만 섞어요.',
                      ),
                    ),
                    for (final pool in mixed)
                      _MixRow(
                        key: ValueKey(pool.id),
                        pool: pool,
                        controller: c,
                        launch: launch,
                      ),
                  ],
                ),
              ),
            for (final paper in papers)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        paper.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${paper.minutes}분 · ${paper.questions.length}/${paper.expected}문항',
                      ),
                      if (paper.questions.first.forecast)
                        const Text(
                          '복원자료의 주제를 참고한 예상문제입니다. 실제 기출이나 복원 원문이 아닙니다.',
                        ),
                      if (paper.questions.first.technicalPractice)
                        Text(
                          paper.profile == 'electrical-craftsman-written'
                              ? '자체 제작 · 연습용으로 과목당 20문항씩 배분했어요. 총점 60점 이상이 목표예요.'
                              : '자체 제작 · 과목당 40점 이상, 평균 60점 이상이 목표예요.',
                        ),
                      if (paper.profile == 'industrial-safety-written')
                        const Text('150분을 초과해 풀면 모의고사 결과 요약은 이 기기에만 저장돼요.'),
                      if (paper.trackId != null ||
                          paper.questions.first.technicalPractice)
                        Text(
                          paper.subjects.map(c.bank.subjectName).join(' · '),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                            height: 1.5,
                          ),
                        ),
                      if (!paper.complete)
                        const Text('원문·정답 검토와 전체 문항 수록이 끝나면 열립니다.')
                      else if (draws[paper] == null)
                        const Text('같은 과목과 배점의 대체 문항이 부족합니다.')
                      else if (!identical(draws[paper], paper.questions))
                        const Text('다른 회차에서 대체 출제합니다.'),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed:
                            draws[paper] == null || current != null || c.busy
                            ? null
                            : () => launch(() => c.startMock(paper)),
                        child: const Text('모의고사 시작'),
                      ),
                    ],
                  ),
                ),
              ),
            for (final draft in (c.state['mobileMockArchive'] as List).reversed)
              Card(
                child: ExpansionTile(
                  title: Text('미채점 보관 · ${draft['title']}'),
                  children: [
                    for (var i = 0; i < draft['ids'].length; i++)
                      ListTile(
                        title: Text('${i + 1}번'),
                        trailing: Text(
                          draft['answers'][draft['ids'][i]] == null
                              ? '미응답'
                              : '${draft['answers'][draft['ids'][i]] + 1}번 선택',
                        ),
                      ),
                  ],
                ),
              ),
            if (c.mockHistory.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '제출한 모의고사',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              for (final result in c.mockHistory.reversed)
                Card(
                  child: ListTile(
                    title: Text(result['title'] as String),
                    subtitle: Text(
                      '${(result['score'] as num).toStringAsFixed(1)}점 · ${dayKey(DateTime.fromMillisecondsSinceEpoch(result['finishedAt'] as int))}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => MockResultScreen(
                          controller: c,
                          result: Map<String, dynamic>.from(result),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
            if (c.mockSummaries.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '다른 기기에서 본 모의고사',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              const Text(
                '점수만 이어집니다. 고른 답은 시험을 본 기기에서 볼 수 있어요.',
                style: TextStyle(height: 1.6),
              ),
              for (final result in c.mockSummaries)
                Card(
                  child: ListTile(
                    title: Text(result['title'] as String),
                    subtitle: Text(
                      '${(result['score'] as num).toStringAsFixed(1)}점 · ${dayKey(DateTime.fromMillisecondsSinceEpoch(result['finishedAt'] as int))}',
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}

class TimedExamScreen extends StatelessWidget {
  const TimedExamScreen({super.key, required this.controller});
  final StudyController controller;
  @override
  Widget build(BuildContext context) => _QuestionTextGate(
    bank: controller.bank,
    questions: controller.validMock
        ? [
            for (final id in controller.activeMock!['ids'])
              controller.bank.byId[id]!,
          ]
        : const [],
    title: '모의고사',
    builder: (_) => _TimedExamView(controller: controller),
  );
}

class _TimedExamView extends StatefulWidget {
  const _TimedExamView({required this.controller});
  final StudyController controller;
  @override
  State<_TimedExamView> createState() => _TimedExamViewState();
}

class _TimedExamViewState extends State<_TimedExamView>
    with WidgetsBindingObserver {
  StudyController get c => widget.controller;
  Timer? timer;
  bool finishing = false;
  final scroll = ScrollController();
  String? examId;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    examId = c.activeMock?['id'] as String?;
    timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => tick());
  }

  @override
  void dispose() {
    timer?.cancel();
    scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) tick();
  }

  Future<void> act(Future<void> Function() action) async {
    if (c.busy || finishing) return;
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('기록을 저장하지 못했습니다. 다시 시도해 주세요.')),
        );
      }
    }
  }

  Future<void> tick() async {
    if (!mounted || c.busy || finishing) return;
    if (c.activeMock != null &&
        c.validMock &&
        mockRemaining(c.activeMock!, DateTime.now()) == 0) {
      finishing = true;
      try {
        await c.finishExpiredMock();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('시간이 끝났습니다. 제출 저장을 다시 시도해 주세요.')),
          );
        }
      } finally {
        finishing = false;
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> submit() async {
    final m = c.activeMock;
    if (m == null || c.busy || finishing) return;
    final blanks = (m['ids'] as List)
        .where(
          (id) =>
              m['answers'][id] == null && c.bank.byId[id]?.autoCredit != true,
        )
        .length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('답안을 제출할까요?'),
        content: Text('미응답 $blanks문항은 오답으로 채점합니다. 제출 후에는 답안을 바꿀 수 없습니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('계속 풀기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('제출하기'),
          ),
        ],
      ),
    );
    if (confirmed == true) await act(() => c.finishMock());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final m = c.activeMock;
      if (m == null) {
        final result = c.mockHistory
            .where((r) => r['id'] == examId)
            .firstOrNull;
        return result == null
            ? Scaffold(
                appBar: AppBar(title: const Text('모의고사')),
                body: const Center(child: Text('진행 중인 모의고사가 없습니다.')),
              )
            : MockResultScreen(
                controller: c,
                result: Map<String, dynamic>.from(result),
              );
      }
      if (!c.validMock) {
        return Scaffold(
          appBar: AppBar(title: const Text('문항 확인 필요')),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('문항 버전이 바뀌어 이어 풀 수 없습니다. 기존 답안은 이 기기에 남습니다.'),
            ),
          ),
        );
      }
      final index = m['index'] as int;
      final q = c.bank.byId[m['ids'][index]]!;
      final paused = m['runningSince'] == null;
      final remaining = mockRemaining(m, DateTime.now());
      final locked = paused || remaining == 0 || c.busy || finishing;
      final split = !paused && _twoPanes(context);
      final stem = <Widget>[
        if (!paused) ...[
          const SizedBox(height: 18),
          Text(
            '${c.bank.subjectName(q.subject)} · 원문 ${q.data['number']}번'
            "${q.data['points'] == null ? '' : ' · ${q.data['points']}점'}",
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _questionStem(q),
            ),
          ),
        ],
      ];
      final answers = ListView(
        controller: scroll,
        padding: const EdgeInsets.all(20),
        children: [
          if (paused)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: FilledButton(
                onPressed: c.busy ? null : () => act(() => c.resumeMock()),
                child: const Text('모의고사 재개'),
              ),
            ),
          if (!paused) ...[
            if (!split) ...stem,
            _AnswerChoices(
              question: q,
              selected: m['answers'][q.id] as int?,
              keyPrefix: 'mock-option',
              onSelect: locked ? null : (i) => act(() => c.chooseMockAnswer(i)),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: locked
                      ? null
                      : () => act(() => c.chooseMockAnswer(null)),
                  child: const Text('답안 지우기'),
                ),
                TextButton.icon(
                  onPressed: locked ? null : () => act(c.flagMock),
                  icon: Icon(
                    (m['flags'] as List).contains(q.id)
                        ? Icons.flag
                        : Icons.flag_outlined,
                  ),
                  label: const Text('다시 볼 문항'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: locked || index == 0
                    ? null
                    : () => act(() async {
                        await c.moveMock(index - 1);
                        if (scroll.hasClients) scroll.jumpTo(0);
                      }),
                child: const Text('이전 문항'),
              ),
              OutlinedButton(
                onPressed: locked || index + 1 >= m['ids'].length
                    ? null
                    : () => act(() async {
                        await c.moveMock(index + 1);
                        if (scroll.hasClients) scroll.jumpTo(0);
                      }),
                child: const Text('다음 문항'),
              ),
            ],
          ),
          ExpansionTile(
            title: const Text('전체 답안 보기'),
            subtitle: const Text('● 답안 저장 · ⚑ 다시 볼 문항'),
            children: [
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < m['ids'].length; i++)
                    OutlinedButton(
                      onPressed: locked
                          ? null
                          : () => act(() async {
                              await c.moveMock(i);
                              if (scroll.hasClients) scroll.jumpTo(0);
                            }),
                      child: Text(
                        '${i + 1}${m['answers'].containsKey(m['ids'][i]) ? ' ●' : ''}${m['flags'].contains(m['ids'][i]) ? ' ⚑' : ''}',
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: c.busy || finishing ? null : submit,
            child: const Text('모의고사 제출'),
          ),
        ],
      );
      return Scaffold(
        appBar: AppBar(
          title: Text(
            '모의고사 · ${index + 1}/${m['ids'].length}',
            style: const TextStyle(fontSize: 17),
          ),
          actions: [
            IconButton(
              tooltip: paused ? '모의고사 재개' : '일시정지',
              onPressed: c.busy
                  ? null
                  : () => act(() => paused ? c.resumeMock() : c.pauseMock()),
              icon: Icon(paused ? Icons.play_arrow : Icons.pause),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        paused
                            ? '일시정지 · ${_mockClock(remaining)}'
                            : '남은 시간 ${_mockClock(remaining)}',
                        key: const ValueKey('mock-timer'),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: remaining < 60000 ? Colors.red.shade700 : pine,
                        ),
                      ),
                      Text(
                        '답안 ${m['answers'].length}개 저장 · 나가도 시간은 흐릅니다.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: split
                    ? _TabletPair(
                        left: ListView(
                          key: ValueKey(q.id),
                          primary: false,
                          padding: const EdgeInsets.all(20),
                          children: stem,
                        ),
                        right: answers,
                      )
                    : answers,
              ),
            ],
          ),
        ),
      );
    },
  );
}

enum _HistoryReview {
  all('전체'),
  wrong('오답'),
  blank('미응답'),
  flagged('시험 중 표시'),
  saved('즐겨찾기');

  const _HistoryReview(this.label);
  final String label;
}

class MockResultScreen extends StatefulWidget {
  const MockResultScreen({
    super.key,
    required this.controller,
    required this.result,
  });
  final StudyController controller;
  final Map<String, dynamic> result;
  @override
  State<MockResultScreen> createState() => _MockResultState();
}

class _MockResultState extends State<MockResultScreen> {
  StudyController get controller => widget.controller;
  Map<String, dynamic> get result => widget.result;
  var filter = _HistoryReview.all;
  Future<void> bookmark(String id) async {
    try {
      await controller.star(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('즐겨찾기를 저장하지 못했어요. 저장 공간을 확인해 주세요.')),
        );
      }
    }
  }

  Future<void> source(BuildContext context, String? url) async {
    try {
      await openSource(url);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('공식 출처를 열지 못했습니다. 연결을 확인해 주세요.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _QuestionTextGate(
      key: ObjectKey(controller.bank),
      bank: controller.bank,
      questions: [
        for (final id in result['ids'] as List) ?controller.bank.byId[id],
      ],
      title: '모의고사 결과',
      builder: results,
    ),
  );

  Widget results(BuildContext context) {
    final c = controller;
    final hann = isHannProfile(result['profile']);
    final mixed = (result['paperId'] as String?)?.startsWith('mixed::') == true;
    final score = result['score'] as num;
    final grade = hannGrade(score, basic: result['profile'] == 'hann-basic');
    final ids = (result['ids'] as List).cast<String>();
    final marked = (result['flags'] as List? ?? const []).toSet();
    final stars = hann ? c.bookmarks.toSet() : const <String>{};
    final groups = {for (final kind in _HistoryReview.values) kind: <int>[]};
    for (var i = 0; i < ids.length; i++) {
      groups[_HistoryReview.all]!.add(i);
      if (!hann) continue;
      final id = ids[i];
      final row = result['results'][id];
      if (row['correct'] == false) {
        groups[row['answer'] == null
                ? _HistoryReview.blank
                : _HistoryReview.wrong]!
            .add(i);
      }
      if (marked.contains(id)) groups[_HistoryReview.flagged]!.add(i);
      if (stars.contains(id)) groups[_HistoryReview.saved]!.add(i);
    }
    final visible = groups[hann ? filter : _HistoryReview.all]!;
    return Scaffold(
      appBar: AppBar(title: const Text('모의고사 결과')),
      body: ListView(
        padding: _mockListPadding(context),
        children: [
          Text(result['title'] as String),
          Text(
            '${score.toStringAsFixed(1)}점',
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: pine,
            ),
          ),
          Text(
            hann
                ? '연습 결과 · $grade'
                : result['profile'] == 'electrical-craftsman-written'
                ? '자체 연습 · 총점 60점 기준 ${result['thresholdMet'] == true ? '충족' : '미달'}'
                : result['profile'] == civilMockProfile
                ? '${result['thresholdMet'] == true ? '모든 과목이 40점 이상이에요' : '40점 미만(과락) 과목이 있어요'}\n합격선은 해마다 다릅니다. 공식 합격 판정이 아닌 연습 결과입니다.'
                : '${result['thresholdMet'] == true ? '평균 60점·과목별 40점 기준 충족' : '평균 60점·과목별 40점 기준 미달'}${result['profile'] == 'realtor-stage2' ? '\n해당 교시의 연습 결과입니다. 2차 전체 합격 판정이 아닙니다.' : '\n공식 합격 판정이 아닌 연습 결과입니다.'}',
          ),
          Text(result['expired'] == true ? '시간 종료로 자동 제출했습니다.' : '답안을 제출했습니다.'),
          if (hann) _RestoreHann(controller: c, run: result),
          _MockInsights(controller: c, result: result),
          const SizedBox(height: 16),
          for (final entry in (result['subjects'] as Map).entries)
            ListTile(
              title: Text(
                c.bank.subjects
                            .where((s) => s['id'] == entry.key)
                            .firstOrNull?['name']
                        as String? ??
                    entry.key as String,
              ),
              subtitle: Text(
                '${entry.value['correct']}/${entry.value['total']}문항 정답',
              ),
              trailing: Text(
                '${(entry.value['score'] as num).toStringAsFixed(1)}점',
              ),
            ),
          if (hann) _HannBreakdown(bank: c.bank, result: result),
          if (mixed) _MixedSources(bank: c.bank, result: result),
          const Divider(),
          const Text(
            '문항별 해설',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          if (hann) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final kind in _HistoryReview.values)
                  ChoiceChip(
                    label: Text('${kind.label} ${groups[kind]!.length}'),
                    selected: filter == kind,
                    onSelected: groups[kind]!.isEmpty && filter != kind
                        ? null
                        : (v) => setState(
                            () => filter = v ? kind : _HistoryReview.all,
                          ),
                  ),
              ],
            ),
            if (visible.isEmpty)
              const Text('해당하는 문항이 없어요. 전체를 눌러 다른 문항을 살펴보세요.'),
          ],
          for (final i in visible)
            Builder(
              key: ValueKey(ids[i]),
              builder: (context) {
                final id = result['ids'][i] as String;
                final q = c.bank.byId[id];
                final row = result['results'][id];
                return ExpansionTile(
                  title: Text(
                    '${i + 1}번 · ${q != null && result['profile'] == civilMockProfile ? '${c.bank.subjectName(q.subject)} · ' : ''}${row['correct']
                        ? '정답'
                        : row['answer'] == null
                        ? '미응답'
                        : '오답'}',
                  ),
                  subtitle: hann && q != null
                      ? Text(
                          [
                            if (marked.contains(id)) '시험 중 표시',
                            if (stars.contains(id)) '즐겨찾기',
                            if (q.autoCredit) '전원 정답',
                            if (q.topic != null) q.topic!,
                          ].join(' · '),
                        )
                      : null,
                  childrenPadding: const EdgeInsets.all(12),
                  children: [
                    if (q?.autoCredit == true)
                      const Text('공식 정정 · 미응답을 포함해 전원 정답 처리한 문항입니다.')
                    else
                      Text(
                        '제출 답안: ${row['answer'] == null ? '미응답' : row['answer'] + 1} · 채점 당시 정답: ${(row['key'] as List).map((v) => v + 1).join(' 또는 ')}',
                      ),
                    if (q != null) ...[
                      if (mixed ||
                          (result['paperId'] as String? ?? '').endsWith(
                            '::filled',
                          ))
                        Text(q.label),
                      if (result['revisions'][id] != q.revision)
                        const Text('이후 정답 버전이 변경되었습니다. 결과 점수는 제출 당시 기준입니다.'),
                      _questionStem(q),
                      _AnswerChoices(
                        question: q,
                        selected: row['answer'] as int?,
                        correct: (row['key'] as List).cast<int>(),
                      ),
                      const Divider(),

                      _Explanation(
                        q,
                        controller: widget.controller,
                        focus:
                            !hann ||
                                q.autoCredit ||
                                result['revisions'][id] != q.revision
                            ? null
                            : <int>{
                                ?(row['answer'] as int?),
                                ...q.key,
                              }.toList(),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (hann)
                            TextButton.icon(
                              onPressed: c.busy ? null : () => bookmark(id),
                              icon: Icon(
                                stars.contains(id)
                                    ? Icons.star
                                    : Icons.star_border,
                              ),
                              label: Text(
                                stars.contains(id) ? '즐겨찾기 해제' : '즐겨찾기 추가',
                              ),
                            ),
                          if (q.official)
                            TextButton(
                              onPressed: () => source(
                                context,
                                q.data['sourceUrl'] as String?,
                              ),
                              child: const Text('문제 원본'),
                            ),
                          if (q.official)
                            TextButton(
                              onPressed: () => source(
                                context,
                                q.data['answerSourceUrl'] as String?,
                              ),
                              child: Text(
                                q.hannPaper != null &&
                                        q.data['answerPublished'] == null
                                    ? '공식 정답 자료'
                                    : '공식 최종정답',
                              ),
                            ),
                        ],
                      ),
                    ] else
                      const Text('현재 자료에 없는 문항입니다. 제출 답안과 점수는 보존됩니다.'),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MixRow extends StatefulWidget {
  const _MixRow({
    super.key,
    required this.pool,
    required this.controller,
    required this.launch,
  });
  final MixedExam pool;
  final StudyController controller;
  final Future<void> Function(Future<void> Function()) launch;

  @override
  State<_MixRow> createState() => _MixRowState();
}

class _MixRowState extends State<_MixRow> {
  MixWindow window = MixWindow.all;
  MixFocus focus = MixFocus.even;

  Set<int>? sources;
  bool matchEras = false;

  @override
  void didUpdateWidget(_MixRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An optional paper may have been removed while the lobby was hidden.
    if (sources != null && !widget.pool.origins.containsAll(sources!)) {
      sources = null;
    }
  }

  Future<void> configure() async {
    var period = window;
    final options = widget.pool.origins;
    final unit = widget.pool.history ? '회' : '년';
    final mode = widget.pool.history ? '회차 직접 선택' : '연도 직접 선택';
    Set<int>? picked = sources?.toSet();
    var priority = focus;
    var byEra = matchEras;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: StatefulBuilder(
            builder: (context, update) {
              final manual = picked;
              final incomplete = manual != null && manual.length < 2;
              final pool = manual != null && !incomplete
                  ? widget.pool.restrict(manual)
                  : widget.pool.within(period);
              final progress = widget.controller.progress;
              final eligible = pool.papers
                  .expand((p) => p.questions)
                  .where((q) => q.mockEligible);
              final wrong = eligible
                  .where((q) => progress[q.id]?['correct'] == false)
                  .length;
              final fresh = eligible
                  .where((q) => progress[q.id] == null)
                  .length;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.pool.name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '출제 기간 · 최신 수록 ${widget.pool.latest.questions.first.year}년 기준',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final item in MixWindow.values)
                        ChoiceChip(
                          label: Text(item.label),
                          selected: manual == null && period == item,
                          onSelected: (_) => update(() {
                            period = item;
                            picked = null;
                          }),
                        ),
                      ChoiceChip(
                        label: Text(mode),
                        selected: manual != null,
                        onSelected: (_) => update(() {
                          picked = manual == null ? <int>{} : null;
                        }),
                      ),
                    ],
                  ),
                  if (manual != null) ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final option in options)
                          FilterChip(
                            label: Text('$option$unit'),
                            selected: manual.contains(option),
                            onSelected: (v) => update(() {
                              if (v) {
                                manual.add(option);
                              } else {
                                manual.remove(option);
                              }
                            }),
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 12,
                      children: [
                        TextButton(
                          onPressed: () => update(() => manual.addAll(options)),
                          child: const Text('모두 선택'),
                        ),
                        TextButton(
                          onPressed: () => update(manual.clear),
                          child: const Text('선택 해제'),
                        ),
                      ],
                    ),
                  ],
                  if (!incomplete) Text(pool.range),
                  if (incomplete)
                    Text('${widget.pool.history ? "회차" : "연도"}를 두 개 이상 선택하세요.')
                  else if (pool.papers.length < 2)
                    const Text('두 회차 이상 필요해요. 기간을 늘려 주세요.'),
                  const SizedBox(height: 20),
                  const Text('출제 방식'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final item in MixFocus.values)
                        ChoiceChip(
                          label: Text(item.label),
                          selected: priority == item,
                          onSelected: (_) => update(() => priority = item),
                        ),
                    ],
                  ),
                  if (!incomplete) Text('안 푼 문제 $fresh개 · 최근 오답 $wrong개'),
                  const SizedBox(height: 8),
                  Text(switch (priority) {
                    MixFocus.even => '연도별로 고르게 섞어요. 같은 해의 문제만 있다면 회차별로 섞어요.',
                    MixFocus.unseen => '풀이 기록이 없는 문제를 먼저 뽑아요. 과목별 문항 수와 배점을 맞추기 위해 부족한 만큼 다른 문제로 채워요.',
                    MixFocus.wrong => '마지막에 틀렸거나 미응답으로 제출한 문제를 먼저 뽑아요. 과목별 문항 수와 배점을 맞추기 위해 부족한 만큼 다른 문제로 채워요.',
                  }),
                  if (widget.pool.history) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('기출 시대 구성 맞추기'),
                      subtitle: Text(
                        incomplete || pool.papers.length < 2
                            ? '회차를 두 개 이상 골라 주세요.'
                            : '제${pool.origin(pool.latest)}회와 같은 순서로 각 번호의 시대와 배점을 맞춰요. 같은 조건 안에서 출제 방식을 적용해요.',
                      ),
                      value: byEra,
                      onChanged: (v) => update(() => byEra = v),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: incomplete || pool.papers.length < 2
                        ? null
                        : () => Navigator.pop(context, true),
                    child: const Text('설정 적용'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    if (mounted && apply == true) {
      setState(() {
        window = period;
        sources = picked;
        matchEras = byEra;
        focus = priority;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pool = sources == null
        ? widget.pool.within(window)
        : widget.pool.restrict(sources!);
    final c = widget.controller;
    final locked = c.activeMock != null || c.busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            pool.name,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          Text(
            '${pool.range} · ${pool.latest.expected}문항 · ${pool.latest.minutes}분',
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: locked ? null : configure,
                icon: const Icon(Icons.tune, size: 18),
                label: Text(
                  '${sources == null ? window.label : pool.selectedLabel} · ${focus.label}${matchEras ? " · 시대 구성" : ""}',
                ),
              ),
              FilledButton(
                onPressed: locked || pool.papers.length < 2
                    ? null
                    : () => widget.launch(
                        () => c.startMixedMock(
                          widget.pool,
                          window: window,
                          sources: sources,
                          matchEras: matchEras,
                          focus: focus,
                        ),
                      ),
                child: const Text('랜덤 시작'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MockInsights extends StatelessWidget {
  const _MockInsights({required this.controller, required this.result});
  final StudyController controller;
  final Map<String, dynamic> result;

  Future<void> retry(
    BuildContext context,
    List<Question> items,
    String label,
  ) async {
    final c = controller;
    if (c.busy) return;
    if (c.session != null &&
        c.session!['paperId'] == null &&
        c.session!['answers'].length < c.session!['ids'].length) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('복습을 시작할까요?'),
          content: const Text('진행 중인 연습은 종료됩니다. 이미 제출한 답과 학습 기록은 남아요.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('복습 시작'),
            ),
          ],
        ),
      );
      if (proceed != true || !context.mounted) return;
    }
    try {
      await c.start(items, label: label);
      if (context.mounted) {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => Reader(controller: c)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('복습을 시작하지 못했어요. 문제지와 저장 공간을 확인해 주세요.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final before = c.previousMock(result);
    final diff = (result['score'] as num) - (before?['score'] as num? ?? 0);
    final misses = c.mockMisses(result);
    final hann = isHannProfile(result['profile']);
    final totalMissed = (result['results'] as Map).values
        .where((v) => v['correct'] == false)
        .length;
    final groups = <String, List<bool>>{};
    for (final id in result['ids'] as List) {
      final q = c.bank.byId[id];
      if (q == null || q.revision != result['revisions'][id] || q.autoCredit) {
        continue;
      }
      final key = hann ? q.data['unit'] as String? : q.subject;
      if (key != null) {
        (groups[key] ??= []).add(result['results'][id]['correct'] == true);
      }
    }
    int right(String key) => groups[key]!.where((v) => v).length;
    double rate(String key) => right(key) / groups[key]!.length;
    final ranked = groups.keys.toList()
      ..sort((a, b) {
        final byRate = rate(a).compareTo(rate(b));
        return byRate != 0
            ? byRate
            : groups[b]!.length.compareTo(groups[a]!.length);
      });
    final weak = ranked.firstOrNull;
    final label = weak == null
        ? ''
        : hann
        ? weak
        : c.bank.subjectName(weak);
    final subset = weak == null
        ? <Question>[]
        : c.mockMisses(
            result,
            unit: hann ? weak : null,
            subject: hann ? null : weak,
          );
    if (before == null && totalMissed == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (before != null)
            Text(
              '직전 ${(before['score'] as num).toStringAsFixed(1)}점 · ${diff.abs() < 0.05 ? "같은 점수" : "${diff.abs().toStringAsFixed(1)}점 ${diff > 0 ? "상승" : "하락"}"}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          if (weak != null && subset.isNotEmpty && groups.length > 1)
            Text(
              '정답률이 가장 낮은 ${hann ? "시대" : "과목"} · $label ${right(weak)}/${groups[weak]!.length}문항',
            ),
          if (misses.length < totalMissed)
            const Text('미저장 문제지나 정답이 변경된 문항은 다시 풀기에서 제외됩니다.'),
          if (misses.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => retry(context, misses, '모의고사 오답 복습'),
                  child: Text('오답·미응답 ${misses.length}문항 다시 풀기'),
                ),
                if (subset.isNotEmpty && subset.length < misses.length)
                  TextButton(
                    onPressed: () => retry(context, subset, '$label 오답 복습'),
                    child: Text('$label ${subset.length}문항 복습'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Use the actual draw, including skipped answers. The list of available
/// papers may have changed since the exam was taken.
class _MixedSources extends StatelessWidget {
  const _MixedSources({required this.bank, required this.result});
  final QuestionBank bank;
  final Map<String, dynamic> result;
  @override
  Widget build(BuildContext context) {
    final history = isHannProfile(result['profile']);
    final picked = <String, List<bool>>{};
    for (final id in result['ids'] as List) {
      final q = bank.byId[id];
      if (q == null || q.revision != result['revisions'][id]) continue;
      final year = q.year;
      final origin = history
          ? '$year년 · 제${(q.data["examId"] as String).split("-").last}회'
          : '$year년';
      (picked[origin] ??= []).add(result['results'][id]['correct'] == true);
    }
    if (picked.isEmpty) return const SizedBox.shrink();
    final keys = picked.keys.toList()..sort((a, b) => b.compareTo(a));
    final available = picked.values.fold<int>(
      0,
      (total, items) => total + items.length,
    );
    final missing = (result['ids'] as List).length - available;
    return ExpansionTile(
      title: Text(history ? '출제 회차별 정답 수' : '출제 연도별 정답 수'),
      children: [
        for (final key in keys)
          ListTile(
            title: Text(key),
            trailing: Text(
              '${picked[key]!.where((x) => x).length}/${picked[key]!.length}문항',
            ),
          ),
        if (missing > 0) Text('현재 문제지와 대조할 수 없는 $missing문항은 집계에서 제외했습니다.'),
      ],
    );
  }
}
