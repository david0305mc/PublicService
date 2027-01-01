part of 'main.dart';

class DrivingMockLobby extends StatefulWidget {
  const DrivingMockLobby({super.key, required this.controller, this.pool});
  final StudyController controller;
  final DrivingPool? pool;
  @override
  State<DrivingMockLobby> createState() => _DrivingMockLobbyState();
}

class _DrivingMockLobbyState extends State<DrivingMockLobby> {
  StudyController get c => widget.controller;
  late final pool = widget.pool == null
      ? DrivingPool.load(c.bank)
      : Future.value(widget.pool!);
  bool working = false, ready = false;
  String? failure;
  @override
  void initState() {
    super.initState();
    prepare();
  }

  Future<void> prepare() async {
    try {
      final files = await ExamFiles.open();
      final ok = await files.matches(
        files.file(drivingDocument),
        drivingDocument,
      );
      if (mounted) setState(() => ready = ok);
    } on Exception {
      // Plain text practice works even without a native document provider.
    }
  }

  Future<void> fileAction({bool pick = false, bool remove = false}) async {
    if (working || c.busy) return;
    if (remove) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('문제은행 PDF를 삭제할까요?'),
          content: const Text('연습 기록은 남아요. 사진과 그림을 다시 보려면 원본이 필요합니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('삭제'),
            ),
          ],
        ),
      );
      if (!mounted || confirm != true) return;
    }
    setState(() {
      working = true;
      failure = null;
    });
    try {
      final files = await ExamFiles.open();
      if (remove) {
        await files.file(drivingDocument).delete();
        ready = false;
      } else {
        ready = await files.install(
          drivingDocument,
          pick: pick,
          progress: (_) {},
        );
      }
    } catch (e) {
      failure = e is HannFileError
          ? e.message
          : '공단 자료실에서 한국어 문제은행 PDF를 직접 받아 선택해 주세요.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> enter(
    DrivingPool data, {
    String? id,
    bool pictures = false,
  }) async {
    if (c.busy || working || pictures && !ready) return;
    try {
      final key = id ?? await c.startDriving(data, pictures: pictures);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              DrivingRunPage(controller: c, pool: data, id: key, hasPdf: ready),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장된 연습과 기기 용량을 확인해 주세요.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('운전면허 모의고사')),
    body: FutureBuilder<DrivingPool>(
      future: pool,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('문제은행을 불러오지 못했습니다.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snap.requireData;
        return ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final runs = c.drivingRuns;
            final drafts = runs.where((r) => r['finishedAt'] == null);
            final locked = working || c.busy || drafts.isNotEmpty;
            final completed = runs
                .where((r) => r['finishedAt'] != null)
                .toList();
            return ListView.builder(
              padding: _mockListPadding(context),
              itemCount: 1 + completed.length,
              itemBuilder: (context, index) {
                if (index > 0) {
                  final run = completed[index - 1];
                  return ListTile(
                    title: Text(
                      '${run["pictures"] ? "유형 혼합" : "문장형"} · ${run["right"]}/40문항 정답',
                    ),
                    subtitle: Text(
                      dayKey(
                        DateTime.fromMillisecondsSinceEpoch(run['finishedAt']),
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => enter(data, id: run['id']),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '한국어 · 40문항 · 40분',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      '1·2종 보통, 대형·특수 · 2026. 11. 30. 시행\n한국도로교통공단 문제은행에서 무작위로 뽑아요.',
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '유형별 개수는 앱 연습용이며 정답 수와 정답률을 보여 드려요. 공식 배점과 합격 판정은 제공하지 않습니다.',
                    ),
                    const Text(
                      '제출 전까지 시간이 흐릅니다. 멈추려면 일시정지를 누르세요. 학습 백업에는 답안과 결과만 포함됩니다.',
                    ),
                    for (final r in drafts)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${r["pictures"] ? "유형 혼합" : "문장형"} · ${r["index"] + 1}/40번',
                              ),
                              if (r['pictures'] && !ready)
                                const Text('사진과 그림을 보려면 아래에서 문제은행을 추가하세요.'),
                              FilledButton(
                                onPressed: c.busy
                                    ? null
                                    : () => enter(data, id: r['id']),
                                child: const Text('이어서 풀기'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      '문장형 40문제',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text('한 개 선택 34문항 · 두 개 선택 6문항'),
                    FilledButton(
                      onPressed: locked ? null : () => enter(data),
                      child: const Text('문장형 시작'),
                    ),
                    const Divider(height: 32),
                    const Text(
                      '유형 혼합 40문제',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text('문장 21 · 사진 7 · 일러스트 6 · 안전표지 5 · 영상 상황 설명 1'),
                    const Text(
                      '사진·그림은 기기에 저장한 공식 PDF에서 불러옵니다. 영상은 장면 설명으로 연습해요.',
                    ),
                    const SizedBox(height: 8),
                    if (working)
                      const LinearProgressIndicator()
                    else if (ready) ...[
                      FilledButton(
                        onPressed: locked
                            ? null
                            : () => enter(data, pictures: true),
                        child: const Text('유형 혼합 시작'),
                      ),
                      if (!drafts.any((r) => r['pictures'] == true))
                        TextButton(
                          onPressed: () => fileAction(remove: true),
                          child: const Text('내 기기의 PDF 삭제'),
                        ),
                    ] else ...[
                      OutlinedButton(
                        onPressed: () => fileAction(),
                        child: const Text('공식 PDF 받기 · 5.1 MB'),
                      ),
                      TextButton(
                        onPressed: () => fileAction(pick: true),
                        child: const Text('내 PDF 선택'),
                      ),
                    ],
                    if (failure != null)
                      Text(
                        failure!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    TextButton(
                      onPressed: () =>
                          _openExamSource(context, drivingDocument),
                      child: const Text('공단 문제은행 자료실'),
                    ),
                    if (completed.isNotEmpty)
                      const Text(
                        '제출한 연습',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                );
              },
            );
          },
        );
      },
    ),
  );
}

class DrivingRunPage extends StatefulWidget {
  const DrivingRunPage({
    super.key,
    required this.controller,
    required this.id,
    required this.pool,
    this.hasPdf = false,
  });
  final bool hasPdf;
  final StudyController controller;
  final String id;
  final DrivingPool pool;
  @override
  State<DrivingRunPage> createState() => _DrivingRunPageState();
}

class _DrivingRunPageState extends State<DrivingRunPage> {
  StudyController get c => widget.controller;
  Map? get run => c.drivingRun(widget.id);
  Timer? timer;
  bool missedOnly = false;
  bool saveError = false;
  @override
  void initState() {
    super.initState();
    if (run?['finishedAt'] == null) {
      timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
      WidgetsBinding.instance.addPostFrameCallback((_) => tick());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void tick() {
    if (!mounted) return;
    final r = run;
    if (r == null || r['finishedAt'] != null) {
      timer?.cancel();
      return;
    }
    if (r['runningSince'] == null) return;
    if (mockRemaining(r, DateTime.now()) == 0 && !saveError && !c.busy) {
      act(DriveAction.submit);
    } else {
      setState(() {});
    }
  }

  Future<void> act(DriveAction action, [int? value]) async {
    if (c.busy) return;
    try {
      await c.drive(widget.id, widget.pool, action, value: value);
      if (mounted && saveError) setState(() => saveError = false);
    } catch (_) {
      if (mounted) setState(() => saveError = true);
    }
  }

  Future<void> submit(int blanks) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('답안을 제출할까요?'),
        content: Text('선택을 마치지 않은 문항은 $blanks개입니다. 두 개를 고르는 문항은 모두 맞아야 정답입니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('돌아가기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('제출'),
          ),
        ],
      ),
    );
    if (mounted && yes == true) await act(DriveAction.submit);
  }

  List<Widget> itemView(DrivingItem q, List answers, {required bool done}) => [
    Text('${q.group} · 원문 ${q.number}번'),
    const SizedBox(height: 12),
    Text(
      q.prompt,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 18,
        height: 1.55,
      ),
    ),
    if (q.region != null && !widget.hasPdf)
      const Text('운전면허 모의고사 화면에서 공식 PDF를 추가하면 이 그림을 볼 수 있어요.')
    else if (q.region case final region?) ...[
      const SizedBox(height: 12),
      Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: q.kind == "안전표지형" ? 360 : 640),
          child: _DocumentRegion(
            key: ValueKey(q.number),
            paper: drivingDocument,
            region: region,
            label: '운전면허 ${q.number}번',
          ),
        ),
      ),
      if (q.number == 931) const Text('왼쪽 A · 오른쪽 B'),
      const Text('한국도로교통공단 · 그림을 누르면 확대됩니다.'),
    ],
    if (q.scene != null)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text('영상 상황 설명\n${q.scene}'),
      ),
    for (final text in q.context) Text('• $text'),
    const SizedBox(height: 12),
    Text('정답 ${q.key.length}개 선택 · ${answers.length}개 선택함'),
    for (final (i, text) in q.choices.indexed)
      ListTile(
        key: ValueKey('drive-${q.number}-$i'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          answers.contains(i + 1) ? Icons.check_circle : Icons.circle_outlined,
        ),
        title: Text('${i + 1}. $text'),
        selected: answers.contains(i + 1),
        subtitle: done && q.key.contains(i + 1) ? const Text('정답') : null,
        onTap: done || c.busy ? null : () => act(DriveAction.answer, i + 1),
      ),
    if (done) ...[
      const Divider(),
      Text(
        '내 답 · ${answers.isEmpty ? "미응답" : answers.join(", ")}    정답 · ${q.key.join(", ")}',
      ),
      const SizedBox(height: 8),
      Text(
        q.notes.isEmpty ? '공단 해설' : '자체 해설',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      Text(q.explanation.isEmpty ? '원본의 해설란이 비어 있습니다.' : q.explanation),
      for (final (i, text) in q.notes.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('${i + 1}번 · $text'),
        ),
    ],
  ];

  Widget results(Map r, List<DrivingItem> questions) {
    final answers = r['answers'] as Map;
    final right = r['right'] as int;
    bool correct(DrivingItem q) =>
        q.correct(answers['${q.number}'] ?? const []);
    final counts = <String, List<DrivingItem>>{};
    for (final q in questions) {
      (counts[q.group] ??= []).add(q);
    }
    final previous =
        c.drivingRuns
            .where(
              (row) =>
                  row['finishedAt'] != null &&
                  row['pictures'] == r['pictures'] &&
                  row['finishedAt'] < r['finishedAt'],
            )
            .toList()
          ..sort((a, b) => (b['finishedAt'] as int).compareTo(a['finishedAt']));
    return Scaffold(
      appBar: AppBar(title: const Text('운전면허 연습 결과')),
      body: ListView(
        padding: _mockListPadding(context),
        children: [
          Text(
            '$right/40문항 정답',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: pine,
            ),
          ),
          Text('정답률 ${(right * 2.5).toStringAsFixed(1)}% · 연습용 결과'),
          if (r['remainingMs'] == 0) const Text('시간이 끝나 자동 제출했어요.'),
          if (previous.isNotEmpty)
            Text('같은 유형의 직전 연습 · ${previous.first["right"]}/40문항 정답'),
          const Divider(),
          for (final e in counts.entries)
            Text(
              '${e.key}   ${e.value.where(correct).length}/${e.value.length}',
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('오답·미응답만 보기'),
            value: missedOnly,
            onChanged: (v) => setState(() => missedOnly = v),
          ),
          if (missedOnly && right == 40) const Text('모든 문제를 맞혔어요.'),
          for (final (index, q) in questions.indexed)
            if (!missedOnly || !correct(q))
              ExpansionTile(
                key: ValueKey(q.number),
                title: Text(
                  '${index + 1}번 · ${correct(q)
                      ? "정답"
                      : answers["${q.number}"] == null
                      ? "미응답"
                      : "오답"}',
                ),
                subtitle: Text(q.group),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: itemView(
                      q,
                      answers['${q.number}'] ?? const [],
                      done: true,
                    ),
                  ),
                ],
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final r = run;
      if (r == null ||
          !(r['numbers'] as List).every(widget.pool.items.containsKey)) {
        return Scaffold(
          appBar: AppBar(title: const Text('운전면허 연습')),
          body: const Center(child: Text('현재 문제은행에서 문항을 찾을 수 없습니다.')),
        );
      }
      final questions = [for (final n in r['numbers']) widget.pool.items[n]!];
      if (r['finishedAt'] != null) return results(r, questions);
      final index = r['index'] as int;
      final q = questions[index];
      final remaining = mockRemaining(r, DateTime.now());
      final paused = r['runningSince'] == null;
      final flags = r['flags'] as List;
      List answers(DrivingItem item) =>
          r['answers']['${item.number}'] ?? const [];
      bool answered(DrivingItem item) =>
          answers(item).length == item.key.length;
      final blanks = questions.where((q) => !answered(q)).length;
      return Scaffold(
        appBar: AppBar(
          title: Text('연습 · ${index + 1}/40'),
          actions: [
            Center(child: Text(_mockClock(remaining))),
            IconButton(
              tooltip: paused ? '연습 재개' : '일시정지',
              onPressed: c.busy
                  ? null
                  : () => act(paused ? DriveAction.resume : DriveAction.pause),
              icon: Icon(paused ? Icons.play_arrow : Icons.pause),
            ),
          ],
        ),
        body: ListView(
          key: ValueKey(index),
          padding: _mockListPadding(context),
          children: [
            if (saveError) const Text('저장하지 못했습니다. 저장 공간을 확인하고 다시 시도해 주세요.'),
            if (remaining == 0)
              FilledButton(
                onPressed: c.busy ? null : () => act(DriveAction.submit),
                child: const Text('시간 종료 · 제출'),
              )
            else if (paused)
              FilledButton(
                onPressed: c.busy ? null : () => act(DriveAction.resume),
                child: const Text('연습 이어 풀기'),
              )
            else ...[
              LinearProgressIndicator(value: (40 - blanks) / 40),
              const SizedBox(height: 14),
              ...itemView(q, answers(q), done: false),
              TextButton.icon(
                icon: Icon(
                  flags.contains(q.number) ? Icons.flag : Icons.flag_outlined,
                ),
                onPressed: c.busy ? null : () => act(DriveAction.flag),
                label: const Text('다시 볼 문항'),
              ),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  OutlinedButton(
                    onPressed: index == 0 || c.busy
                        ? null
                        : () => act(DriveAction.move, index - 1),
                    child: const Text('이전 문항'),
                  ),
                  OutlinedButton(
                    onPressed: index == 39 || c.busy
                        ? null
                        : () => act(DriveAction.move, index + 1),
                    child: const Text('다음 문항'),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text('전체 답안 · ${40 - blanks}/40'),
                subtitle: const Text('● 선택 완료 · ⚑ 다시 볼 문항'),
                children: [
                  Wrap(
                    spacing: 4,
                    children: [
                      for (final (i, item) in questions.indexed)
                        OutlinedButton(
                          onPressed: c.busy
                              ? null
                              : () => act(DriveAction.move, i),
                          child: Text(
                            '${i + 1}${answered(item) ? " ●" : ""}${flags.contains(item.number) ? " ⚑" : ""}',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: c.busy ? null : () => submit(blanks),
                child: const Text('연습 제출'),
              ),
            ],
          ],
        ),
      );
    },
  );
}
