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
        appBar: AppBar(title: const Text('실전 모의고사')),
        body: ListView(
          padding: _mockListPadding(context),
          children: [
            const Text(
              '답은 제출 후 한 번에 채점합니다. 앱을 나가도 시간이 흐르며, 일시정지를 누르면 멈춥니다.',
              style: TextStyle(height: 1.6),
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
                            : '문항 버전이 변경되었습니다. 원래 기록은 이 기기에 남습니다.',
                      ),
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
            if (mixed.isNotEmpty)
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.shuffle),
                  title: const Text('랜덤 모의고사'),
                  subtitle: const Text('여러 연도·회차의 기출을 과목별로 섞어요.'),
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        '시간은 가장 최근 수록 회차 기준이며, 정답은 각 문항의 출제 당시 기준입니다.',
                      ),
                    ),
                    for (final pool in mixed)
                      ListTile(
                        title: Text(pool.name),
                        subtitle: Text(
                          '${pool.range}\n${pool.latest.expected}문항 · ${pool.latest.minutes}분',
                        ),
                        isThreeLine: true,
                        trailing: FilledButton(
                          onPressed: current != null || c.busy
                              ? null
                              : () => launch(() => c.startMixedMock(pool)),
                          child: const Text('랜덤 시작'),
                        ),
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
                      if (paper.trackId != null)
                        Text(
                          paper.subjects.map(c.bank.subjectName).join(' · '),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                            height: 1.5,
                          ),
                        ),
                      if (!paper.available)
                        const Text('원문·정답 검토와 전체 문항 수록이 끝나면 열립니다.'),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: !paper.available || current != null || c.busy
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
          Text('${c.bank.subjectName(q.subject)} · 원문 ${q.data['number']}번'),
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

class MockResultScreen extends StatelessWidget {
  const MockResultScreen({
    super.key,
    required this.controller,
    required this.result,
  });
  final StudyController controller;
  final Map<String, dynamic> result;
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
  Widget build(BuildContext context) => _QuestionTextGate(
    bank: controller.bank,
    questions: [
      for (final id in result['ids'] as List) ?controller.bank.byId[id],
    ],
    title: '모의고사 결과',
    builder: results,
  );

  Widget results(BuildContext context) {
    final c = controller;
    final hann = isHannProfile(result['profile']);
    final score = result['score'] as num;
    final grade = hannGrade(score, basic: result['profile'] == 'hann-basic');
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
                : result['profile'] == civilMockProfile
                ? '${result['thresholdMet'] == true ? '모든 과목이 40점 이상이에요' : '40점 미만(과락) 과목이 있어요'}\n합격선은 해마다 다릅니다. 공식 합격 판정이 아닌 연습 결과입니다.'
                : '${result['thresholdMet'] == true ? '평균 60점·과목별 40점 기준 충족' : '평균 60점·과목별 40점 기준 미달'}${result['profile'] == 'realtor-stage2' ? '\n해당 교시의 연습 결과입니다. 2차 전체 합격 판정이 아닙니다.' : '\n공식 합격 판정이 아닌 연습 결과입니다.'}',
          ),
          Text(result['expired'] == true ? '시간 종료로 자동 제출했습니다.' : '답안을 제출했습니다.'),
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
          const Divider(),
          const Text(
            '문항별 해설',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          for (var i = 0; i < result['ids'].length; i++)
            Builder(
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
                  childrenPadding: const EdgeInsets.all(12),
                  children: [
                    if (q?.autoCredit == true)
                      const Text('공식 정정 · 미응답을 포함해 전원 정답 처리한 문항입니다.')
                    else
                      Text(
                        '제출 답안: ${row['answer'] == null ? '미응답' : row['answer'] + 1} · 채점 당시 정답: ${(row['key'] as List).map((v) => v + 1).join(' 또는 ')}',
                      ),
                    if (q != null) ...[
                      if ((result['paperId'] as String?)?.startsWith(
                            'mixed::',
                          ) ==
                          true)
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
                      if (q.topic != null)
                        Text(
                          "${q.data['unit']} · ${q.topic}",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      Text(q.explanation),
                      if (q.solutionHtml.isNotEmpty) PaperHtml(q.solutionHtml),
                      for (final entry in q.choiceNotes.asMap().entries)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('${entry.key + 1}번 · ${entry.value}'),
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: () =>
                                source(context, q.data['sourceUrl'] as String?),
                            child: const Text('문제 원본'),
                          ),
                          TextButton(
                            onPressed: () => source(
                              context,
                              q.data['answerSourceUrl'] as String?,
                            ),
                            child: const Text('공식 최종정답'),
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
