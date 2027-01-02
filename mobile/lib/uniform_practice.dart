part of 'exam_guides.dart';

class PracticePdf extends ExamDocument {
  PracticePdf(this.meta);
  final ExamGuideData meta;
  @override
  String get name => meta['name'];
  @override
  String get sha => meta['sha'];
  @override
  int get size => meta['bytes'];
  @override
  String get source => meta['url'];
  @override
  String get download => throw UnsupportedError('직접 선택한 PDF만 사용합니다.');
  int get pages => meta['pages'];
}

class PracticeItem {
  PracticeItem(
    this.guide,
    this.item,
    this.number,
    this.pdf,
    this.page,
    this.alerts,
  );
  final ExamGuideData guide, item;
  final int number;
  final PracticePdf? pdf;
  final int? page;
  final List<String> alerts;
  String get date => guide['examDate'];
  String get subject => guide['subject'];
  String get name => pdf?.name ?? guide['exam'];
  // Shared fire questions retain the special-recruitment key, even when renumbered.
  String get recordKey =>
      "${guide['agency']}|$date|$subject|${item['number']}|${item['answer']}";
  bool accepts(int? choice) => switch (item['answer']) {
    final List options => options.contains(choice),
    final int key => key == choice,
    _ => false,
  };
}

Future<List<PracticeItem>> practiceItems(List<ExamGuideData> guides) async {
  final rows = jsonDecode(
    await rootBundle.loadString('content/uniform-papers.json'),
  ) as List;
  final result = <PracticeItem>[];
  for (final row in rows) {
    final pdf = row['format'] == 'hwp' ? null : PracticePdf(row);
    for (final section in row['sections']) {
      final guide = guides.singleWhere(
        (g) =>
            g['examDate'] == row['date'] &&
            g['subject'] == section['subject'] &&
            (g['agency'] == '경찰청' || g['agency'] == '소방청'),
      );
      final public = section['public'] == true;
      final questions = [
        ...(guide['items'] as List).cast<ExamGuideData>(),
        for (final held in guide['pending'])
          if (held['officialAnswer'] != null)
            <String, dynamic>{
              'number': held['number'],
              'answer': held['officialAnswer'],
              'reason': held['reason'],
            },
      ]..sort((a, b) => (a['number'] as int).compareTo(b['number'] as int));
      for (final item in questions) {
        final n = item['number'] as int;
        final number = public
            ? (guide['publicNumbers'] as List).indexOf(n) + 1
            : n;
        if (number == 0) continue;
        final page = pdf == null ? null : section['pages']['$n'] as int;
        final alerts = (section['alerts']?['$n'] as List? ?? const [])
            .cast<String>();
        result.add(PracticeItem(guide, item, number, pdf, page, alerts));
      }
    }
  }
  return result;
}

const _policeCounts = {'헌법': 20, '형사법': 40, '경찰학': 40};
const _fireCounts = {'소방학개론': 25, '소방관계법규': 25, '행정법총론': 25};

const _fireSpecial = {
  '일반': '소방관계법규',
  '구급': '응급처치학개론',
  '화학': '화학개론',
  '정보통신': '컴퓨터일반',
};

/// Round-robin sampling avoids a random paper consisting of just one year.
List<PracticeItem> practiceMock(
  List<PracticeItem> rows, {
  bool fire = false,
  bool special = false,
  String field = '일반',
  Random? random,
}) {
  final result = <PracticeItem>[];
  final counts = !fire
      ? _policeCounts
      : special
      ? {'소방학개론': 25, _fireSpecial[field]!: 40}
      : _fireCounts;
  final fireName = special ? '2026 소방 경채' : '2026 소방 공채';
  for (final entry in counts.entries) {
    final groups = <String, List<PracticeItem>>{};
    for (final q in rows.where(
      (q) =>
          q.subject == entry.key &&
          (fire ? q.name == fireName : q.guide['agency'] == '경찰청'),
    )) {
      (groups[q.date] ??= []).add(q);
    }
    if (groups.values.fold<int>(0, (n, list) => n + list.length) <
        entry.value) {
      return [];
    }
    final buckets = groups.values.toList();
    if (buckets.length == 1) {
      result.addAll(buckets.single);
      continue;
    }
    for (final bucket in buckets) {
      bucket.shuffle(random);
    }
    buckets.shuffle(random);
    for (var i = 0; i < entry.value; i++) {
      result.add(buckets[i % buckets.length].removeLast());
      buckets.removeWhere((list) => list.isEmpty);
    }
  }
  return result;
}

extension PaperResults on StudyController {
  Future<void> recordPaper(List<PracticeItem> items, Map<int, int> answers) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return change((state) {
      final results = state['mobilePaperResults'] ??= <String, dynamic>{};
      for (final (i, item) in items.indexed) {
        results[item.recordKey] = {'at': stamp, 'choice': answers[i] ?? 0};
      }
    });
  }

  List<PracticeItem> uniformMistakes(
    Iterable<PracticeItem> items,
    Set<String> saved,
  ) {
    final mistakes = <String, PracticeItem>{};
    for (final q in items) {
      final row = state['mobilePaperResults']?[q.recordKey];
      if (row != null &&
          !q.accepts(row['choice']) &&
          (!mistakes.containsKey(q.recordKey) || saved.contains(q.pdf?.sha))) {
        mistakes[q.recordKey] = q;
      }
    }
    return mistakes.values.toList();
  }
}

class UniformPractice extends StatefulWidget {
  final StudyController? controller;
  const UniformPractice({
    super.key,
    this.controller,
    this.fire = false,
    this.catalog,
  });
  final Future<List<PracticeItem>>? catalog;
  final bool fire;
  @override
  State<UniformPractice> createState() => _UniformPracticeState();
}

class _UniformPracticeState extends State<UniformPractice> {
  final saved = <String>{};
  late bool fire = widget.fire;
  bool busy = false;
  late final Future<List<PracticeItem>> loading = load();

  Future<List<PracticeItem>> load() async {
    final rows =
        await (widget.catalog ?? loadPaperCatalog().then(practiceItems));
    try {
      final files = await ExamFiles.open();
      for (final pdf
          in rows.map((q) => q.pdf).whereType<PracticePdf>().toSet()) {
        if (await files.matches(files.file(pdf), pdf)) saved.add(pdf.sha);
      }
    } on Exception {
      // A missing platform picker must not block the answer-only mode.
    }
    return rows;
  }

  Future<void> remove(PracticePdf pdf) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${pdf.name} PDF를 삭제할까요?'),
        content: const Text('앱에 저장된 사본만 삭제합니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      final file = (await ExamFiles.open()).file(pdf);
      if (await file.exists()) {
        await file.delete();
      }
      saved.remove(pdf.sha);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('PDF를 삭제하지 못했어요.')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> select(PracticePdf pdf) async {
    setState(() => busy = true);
    try {
      final files = await ExamFiles.open();
      if (await files.install(pdf, pick: true, progress: (_) {})) {
        saved.add(pdf.sha);
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('파일을 확인하지 못했어요. 안내된 회차의 PDF를 편집 없이 선택해 주세요.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> run(List<PracticeItem> items, {bool timed = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PracticeReader(
          controller: widget.controller,
          items: items,
          saved: saved,
          timed: timed,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('경찰·소방 기출 연습')),
    body: SafeArea(
      child: FutureBuilder<List<PracticeItem>>(
        future: loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('시험지 목록을 불러오지 못했어요.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final groups = <String, List<PracticeItem>>{};
          for (final item in snapshot.requireData.where(
            (q) => q.guide['agency'] == (fire ? '소방청' : '경찰청'),
          )) {
            (groups[fire ? item.name : item.date] ??= []).add(item);
          }
          final mistakes =
              widget.controller?.uniformMistakes(
                groups.values.expand((list) => list),
                saved,
              ) ??
              <PracticeItem>[];
          final ready = groups.values
              .expand((list) => list)
              .where((q) => saved.contains(q.pdf?.sha))
              .toList();
          final mixed =
              !fire &&
              ready.map((q) => q.date).toSet().length >= 2 &&
              _policeCounts.keys.every(
                (s) =>
                    ready
                        .where((q) => q.subject == s)
                        .map((q) => q.date)
                        .toSet()
                        .length >=
                    2,
              );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final b in [false, true])
                    ChoiceChip(
                      label: Text(b ? '소방' : '경찰'),
                      selected: fire == b,
                      onSelected: busy ? null : (_) => setState(() => fire = b),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                fire
                    ? '공채와 경채 PDF를 구분해 주세요. 화학개론과 컴퓨터일반은 제출 후 선지별 해설을 볼 수 있어요. 응급처치학개론 4문항은 공식 정답으로 채점하고 해설은 검토 중이에요.'
                    : '경찰청 공식 정답으로 채점해요. PDF는 별도 열람본으로 공식 HWP와 차이가 있을 수 있어요. 2026년 1차는 최종정답 확인 중입니다.',
              ),
              const SizedBox(height: 8),
              const Text(
                '시간제 모의고사는 화면을 벗어나도 시간이 흐릅니다. PDF를 한 번 선택하면 기기에서 바로 볼 수 있어요. 파일 없이 시작하면 별도로 펼친 시험지를 보며 답을 입력하세요. 채점하면 오답과 미응답이 이 기기에 남고 다시 맞히면 목록에서 빠져요.',
              ),
              if (mistakes.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.replay),
                  onPressed: busy ? null : () => run(mistakes),
                  label: Text('오답·미응답 ${mistakes.length}문항 복습'),
                ),
              if (!fire) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.shuffle),
                  label: const Text('혼합 모의고사 · 100문항 / 100분'),
                  onPressed: mixed && !busy
                      ? () => run(practiceMock(ready), timed: true)
                      : null,
                ),
                if (!mixed) const Text('헌법·형사법·경찰학별로 두 회차 이상의 PDF가 필요해요.'),
              ],
              if (busy) const LinearProgressIndicator(),
              for (final list in groups.values) paper(list),
            ],
          );
        },
      ),
    ),
  );

  Widget paper(List<PracticeItem> items) {
    final first = items.first;
    final files = items.map((q) => q.pdf).whereType<PracticePdf>().toSet();
    final special = first.name == '2026 소방 경채';
    final mocks = {
      for (final field in special ? _fireSpecial.keys : const ['일반'])
        field: practiceMock(items, fire: fire, special: special, field: field),
    };
    final link = first.guide['paperUrl'] ?? first.guide['links'][0]['url'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fire ? first.name : first.guide['exam'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${first.date} · ${files.isEmpty ? "HWP 별도 열람" : "PDF ${files.where((file) => saved.contains(file.sha)).length}/${files.length}개 연결"}',
            ),
            _SourceLink('공식 공고', link),
            for (final pdf in files)
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (files.length > 1)
                    Text(items.firstWhere((q) => q.pdf == pdf).subject),
                  if (saved.contains(pdf.sha))
                    TextButton(
                      onPressed: busy ? null : () => remove(pdf),
                      child: const Text('저장한 PDF 삭제'),
                    )
                  else ...[
                    if (!fire) _SourceLink('PDF 열람본', pdf.source),
                    OutlinedButton(
                      onPressed: busy ? null : () => select(pdf),
                      child: const Text('내 PDF 선택'),
                    ),
                  ],
                ],
              ),
            if (first.date == '2022-08-20')
              const Text('경찰학 31번은 공식 정답이 없어 과목 연습만 지원해요.'),
            for (final entry in mocks.entries)
              if (entry.value.isNotEmpty)
                FilledButton(
                  onPressed: busy ? null : () => run(entry.value, timed: true),
                  child: Text(
                    '${special ? "경채 ${entry.key}" : "공채"} 모의고사 · ${entry.value.length}문항 / ${entry.value.length}분',
                  ),
                ),
            Wrap(
              spacing: 6,
              children: [
                for (final subject in items.map((q) => q.subject).toSet())
                  ActionChip(
                    label: Text(subject),
                    onPressed: busy
                        ? null
                        : () => run(
                            items.where((q) => q.subject == subject).toList(),
                          ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PracticeReader extends StatefulWidget {
  final StudyController? controller;
  const PracticeReader({
    this.controller,
    super.key,
    required this.items,
    required this.saved,
    this.timed = false,
    this.now = DateTime.now,
  });
  final List<PracticeItem> items;
  final Set<String> saved;
  final bool timed;
  final DateTime Function() now;
  @override
  State<PracticeReader> createState() => _PracticeReaderState();
}

class _PracticeReaderState extends State<PracticeReader> {
  final answers = <int, int>{};
  final flags = <int>{};
  late final items = widget.items;
  int index = 0;
  bool done = false;
  bool summary = false;
  Timer? ticker;
  late final DateTime deadline;
  late int seconds = items.length * 60;
  PracticeItem get q => items[index];
  bool correct(int i) => items[i].accepts(answers[i]);
  List<int> get wrong => [
    for (int i = 0; i < items.length; i++)
      if (!correct(i)) i,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.timed) {
      deadline = widget.now().add(Duration(minutes: items.length));
      ticker = Timer.periodic(const Duration(seconds: 1), (_) => checkTime());
    }
  }

  bool checkTime() {
    if (done) return false;
    if (!widget.timed) return true;
    final left = (deadline.difference(widget.now()).inMilliseconds / 1000)
        .ceil();
    if (left <= 0) {
      finish();
      return false;
    }
    if (left != seconds) setState(() => seconds = left);
    return true;
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  Future<void> persist() async {
    try {
      await widget.controller?.recordPaper(items, answers);
    } on Exception catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('복습 기록을 저장하지 못했어요.'),
            action: SnackBarAction(
              label: '다시 저장',
              onPressed: () {
                if (mounted) persist();
              },
            ),
          ),
        );
      }
    } on StateError {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('다른 기록을 저장하는 중입니다. 이번 답안은 저장되지 않았어요.')),
        );
      }
    }
  }

  void finish() {
    unawaited(persist());
    ticker?.cancel();
    setState(() {
      done = true;
      summary = true;
    });
  }

  Future<bool> confirm(String title, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('계속 풀기'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> submit() async {
    if (await confirm(
          '미응답 ${items.length - answers.length}문항을 오답으로 채점할까요?',
          '제출',
        ) &&
        mounted &&
        !done) {
      finish();
    }
  }

  void move(int i) => setState(() {
    index = i;
    summary = false;
  });

  Widget grid(Iterable<int> indices) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final i in indices)
        ActionChip(
          avatar: Icon(
            done
                ? (correct(i) ? Icons.check : Icons.close)
                : flags.contains(i)
                ? Icons.flag
                : answers.containsKey(i)
                ? Icons.check_circle
                : Icons.circle_outlined,
            size: 16,
          ),
          label: Text('${i + 1}${flags.contains(i) ? " ★" : ""}'),
          onPressed: () => move(i),
        ),
    ],
  );

  Widget report() {
    final mistakes = wrong;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (done) ...[
          Text(
            '정답 ${items.length - mistakes.length} / ${items.length}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text('미응답 ${items.length - answers.length}문항 포함 · 시험일 기준'),
          for (final s in items.map((q) => q.subject).toSet())
            Text(
              '$s  ${items.where((v) => v.subject == s).length - mistakes.where((i) => items[i].subject == s).length} / ${items.where((v) => v.subject == s).length}',
            ),
          if (mistakes.isNotEmpty)
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => PracticeReader(
                    items: [for (final i in mistakes) items[i]],
                    controller: widget.controller,
                    saved: widget.saved,
                  ),
                ),
              ),
              child: Text('오답·미응답 ${mistakes.length}문항 다시 풀기'),
            ),
        ] else
          Text('응답 ${answers.length} / ${items.length} · 별표는 검토할 문제예요.'),
        if (flags.isNotEmpty) ...[const Text('표시한 문항'), grid(flags)],
        const SizedBox(height: 12),
        Text(done ? '번호를 눌러 정답 확인' : '번호로 이동'),
        grid(Iterable.generate(items.length)),
      ],
    );
  }

  Widget question() {
    final pdf = q.pdf;
    final linked = pdf != null && widget.saved.contains(pdf.sha);
    final answer = answers[index];
    final item = q.item;
    return ListView(
      key: ValueKey(index),
      padding: const EdgeInsets.all(14),
      children: [
        Text(
          '${q.name} · ${q.subject} ${q.number}번',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (done) ...[
          Text(
            '${correct(index) ? "정답" : "오답"} · 내 답 ${answer == null ? "미응답" : "$answer번"} · ${guideAnswerLabel(item["answer"])}',
          ),
          if (item['summary'] == null) ...[
            if (item['reason'] case final String reason) ...[
              const Text('공식 정답 · 해설 검토 중'),
              Text(reason),
              if (q.subject == '응급처치학개론')
                const Text('시험 검토용입니다. 실제 구조·진단·처치에 사용하지 마세요.'),
            ] else
              const Text('공식 정답 · 채점 전용'),
          ] else ...[
            Text(item['topic'], style: Theme.of(context).textTheme.titleMedium),
            const Text('시험일 기준 자체 해설 · 전문 감수 전'),
            for (final note in q.alerts)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(note),
                ),
              ),
            Text(item['summary']),
            ..._choiceNotes(item['notes']),
            for (final id in item['sources'] ?? const [])
              if (q.guide['sources'][id] case final Map source)
                _SourceLink(source['label'], source['url']),
          ],
        ],
        if (linked)
          _PracticePage(key: ValueKey(index), pdf: pdf, initial: q.page!)
        else ...[
          const SizedBox(height: 12),
          Text('별도로 연 시험지에서 ${q.subject} ${q.number}번을 확인하세요.'),
          _SourceLink(
            '공식 공고',
            q.guide['paperUrl'] ?? q.guide['links'][0]['url'],
          ),
          if (pdf != null && q.guide['agency'] == '경찰청')
            _SourceLink('PDF 열람본', pdf.source),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: done && summary,
    onPopInvokedWithResult: (popped, _) async {
      if (popped) return;
      if (done) {
        setState(() => summary = true);
        return;
      }
      if (await confirm('풀이를 종료하면 이번 답안이 사라져요.', '종료') &&
          context.mounted &&
          !done) {
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          done
              ? '채점 결과'
              : widget.timed
              ? '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")}'
              : '과목 연습',
        ),
        actions: [
          if (!summary && !done)
            IconButton(
              tooltip: '검토 표시',
              icon: Icon(
                flags.contains(index) ? Icons.star : Icons.star_border,
              ),
              onPressed: () => setState(() {
                if (!flags.add(index)) flags.remove(index);
              }),
            ),
          IconButton(
            tooltip: summary ? '문제로 돌아가기' : '문항 목록',
            icon: Icon(summary ? Icons.description : Icons.grid_view),
            onPressed: () => setState(() => summary = !summary),
          ),
          if (!done) TextButton(onPressed: submit, child: const Text('채점')),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: summary ? report() : question()),
            if (!summary) ...[
              if (!done)
                Wrap(
                  spacing: 8,
                  children: [
                    for (int n = 1; n <= 4; n++)
                      ChoiceChip(
                        label: Text('$n번'),
                        selected: answers[index] == n,
                        onSelected: (on) {
                          if (checkTime()) {
                            setState(() {
                              if (on) {
                                answers[index] = n;
                              } else {
                                answers.remove(index);
                              }
                            });
                          }
                        },
                      ),
                  ],
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: '이전 문항',
                    onPressed: index == 0 ? null : () => move(index - 1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${index + 1} / ${items.length}'),
                  if (index + 1 < items.length)
                    IconButton(
                      tooltip: '다음 문항',
                      onPressed: () => move(index + 1),
                      icon: const Icon(Icons.chevron_right),
                    )
                  else
                    TextButton(
                      onPressed: done
                          ? () => setState(() => summary = true)
                          : submit,
                      child: Text(done ? '결과' : '제출하기'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _PracticePage extends StatefulWidget {
  const _PracticePage({super.key, required this.pdf, required this.initial});
  final PracticePdf pdf;
  final int initial;
  @override
  State<_PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<_PracticePage> {
  late int page = widget.initial;
  late Future<Uint8List> image = render();
  Future<Uint8List> render() =>
      ExamFiles.render(widget.pdf, [page, 0, 0, 1456, 2064]);
  void go(int n) => setState(() {
    page = n;
    image = render();
  });
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: '이전 쪽',
            onPressed: page > 1 ? () => go(page - 1) : null,
            icon: const Icon(Icons.arrow_back),
          ),
          Text('PDF $page / ${widget.pdf.pages}쪽'),
          IconButton(
            tooltip: '다음 쪽',
            onPressed: page < widget.pdf.pages ? () => go(page + 1) : null,
            icon: const Icon(Icons.arrow_forward),
          ),
        ],
      ),
      FutureBuilder<Uint8List>(
        key: ValueKey(page),
        future: image,
        builder: (context, snap) {
          if (snap.hasError) {
            return TextButton(
              onPressed: () => go(page),
              child: const Text('문제지 다시 열기'),
            );
          }
          if (!snap.hasData) return const CircularProgressIndicator();
          return GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => Dialog.fullscreen(
                child: Scaffold(
                  appBar: AppBar(title: Text('PDF $page쪽')),
                  body: InteractiveViewer(
                    maxScale: 6,
                    child: Center(child: Image.memory(snap.requireData)),
                  ),
                ),
              ),
            ),
            child: Column(
              children: [const Text('눌러서 확대'), Image.memory(snap.requireData)],
            ),
          );
        },
      ),
    ],
  );
}
