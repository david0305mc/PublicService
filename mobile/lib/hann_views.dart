part of 'main.dart';

// Some native PDF renderers omit layers inside drawings of phone screens.
// Describe the visible elements only, without naming the answer.
const _figureDescriptions = {
  'hann-74-advanced-33':
      '세 화면에 차례로 여행권, 사탕수수밭에서 일하는 사람들, 태극기와 함께 찍은 단체 사진이 있습니다.',
  'hann-73-advanced-39':
      '영상에는 다리 아래로 양 떼를 모는 사람들이 보입니다. 영상 제목은 ‘북선의 양은 말한다’입니다.',
  'hann-72-advanced-26':
      '제주도 모양의 섬에 두 학생과 흰옷을 입고 앉은 인물이 있습니다. 인물 옆 건물에는 ‘귤림 서원’이라고 적혀 있습니다.',
  'hann-60-advanced-32': '태블릿 속 옛 사진에는 왼쪽에 황궁우, 오른쪽에 환구단이 표시되어 있습니다.',
};

Widget _questionStem(Question q) {
  final paper = q.hannPaper;
  if (paper == null) return PaperHtml(q.presentation.stem);
  final regions = paper.regions(q.data['number'] as int);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (regions.length > 1)
        _DocumentRegion(
          key: ValueKey('${q.id}:shared'),
          paper: paper,
          region: regions.first,
          label: '${paper.name} · 공통 자료',
        ),
      _HannPrint(q, 0, key: ValueKey('${q.id}:print')),
      if (_figureDescriptions[q.id] case final description?)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('그림 설명 · $description'),
        ),
      const Text(
        '국사편찬위원회 · 원문을 누르면 확대됩니다.',
        style: TextStyle(fontSize: 12, color: Colors.black54),
      ),
    ],
  );
}

// The header and buttons can live in separate panes. Render the source only
// once per visible question. Dropping the last widget releases the bytes.
class _HannPage extends ValueNotifier<Future<Uint8List>> {
  _HannPage(this.question) : super(_load(question));
  final Question question;
  static final _visible = <Question, _HannPage>{};
  int _users = 0;
  static Future<Uint8List> _load(Question q) {
    final p = q.hannPaper!;
    return HannFiles.render(p, p.regions(q.data['number'] as int).last);
  }

  static _HannPage acquire(Question q) {
    final page = _visible.putIfAbsent(q, () => _HannPage(q));
    page._users++;
    return page;
  }

  void retry() => value = _load(question);
  void release() {
    if (--_users == 0) {
      _visible.remove(question);
      dispose();
    }
  }
}

class _HannPrint extends StatefulWidget {
  const _HannPrint(this.question, this.index, {required super.key});
  final Question question;
  final int index;
  @override
  State<_HannPrint> createState() => _HannPrintState();
}

class _HannPrintState extends State<_HannPrint> {
  late _HannPage page = _HannPage.acquire(widget.question);
  @override
  void didUpdateWidget(_HannPrint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question != widget.question) {
      page.release();
      page = _HannPage.acquire(widget.question);
    }
  }

  @override
  void dispose() {
    page.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final paper = q.hannPaper!;
    final layout = q.hannLayout!;
    final prompt = widget.index == 0;
    final box = paper.regions(q.data['number'] as int).last;
    final width = box[3] - box[1], height = box[4] - box[2];
    final picker = _ZoomPicker.maybeOf(context);
    return ValueListenableBuilder(
      valueListenable: page,
      builder: (context, loading, _) => FutureBuilder<Uint8List>(
        future: loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            if (!prompt) return const Text('원문을 확인해 주세요.');
            return Column(
              children: [
                const Text('문제지를 읽을 수 없습니다.'),
                TextButton(onPressed: page.retry, child: const Text('다시 시도')),
                TextButton(
                  onPressed: () => _openExamSource(context, paper),
                  child: const Text('공식 원문'),
                ),
              ],
            );
          }
          final bytes = snapshot.data;
          if (bytes == null) {
            return const SizedBox(
              height: 26,
              child: Center(child: LinearProgressIndicator()),
            );
          }
          Widget clip(int l, int t, int r, int b, {Key? key}) {
            final w = r - l, h = b - t;
            return AspectRatio(
              aspectRatio: w / h,
              child: ClipRect(
                child: FractionallySizedBox(
                  key: key,
                  widthFactor: width / w,
                  heightFactor: height / h,
                  alignment: Alignment(
                    w == width ? 0 : 2 * l / (width - w) - 1,
                    h == height ? 0 : 2 * t / (height - h) - 1,
                  ),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.fill,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            );
          }

          final size = MediaQuery.textScalerOf(context).scale(prompt ? 18 : 16);
          final print = LayoutBuilder(
            builder: (context, c) {
              final pieces = <Widget>[];
              for (final line in layout.lines[widget.index]) {
                final top = line[1], bottom = line[3];
                final scale = size / (bottom - top - 8);
                var left = line.first;
                for (final right in HannLayout.breaks(
                  line,
                  c.maxWidth / scale,
                )) {
                  pieces.add(
                    SizedBox(
                      width: ((right - left) * scale).clamp(0.0, c.maxWidth),
                      child: clip(left, top, right, bottom),
                    ),
                  );
                  left = right;
                }
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: pieces,
              );
            },
          );
          if (!prompt) {
            return Semantics(label: '${widget.index}번 보기', child: print);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label: '${q.prompt} · 전체 원문 확대',
                child: InkWell(
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog.fullscreen(
                      child: Scaffold(
                        appBar: AppBar(title: Text(q.prompt)),
                        bottomNavigationBar: picker?.bar(),
                        body: SafeArea(
                          child: SizedBox.expand(
                            child: InteractiveViewer(
                              maxScale: 8,
                              child: Image.memory(bytes, fit: BoxFit.contain),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ColoredBox(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: print,
                        ),
                      ),
                      if (layout.hasMaterial)
                        clip(
                          0,
                          layout.start,
                          width,
                          layout.end,
                          key: ValueKey('${q.id}:material'),
                        ),
                    ],
                  ),
                ),
              ),
              ExpansionTile(
                key: ValueKey('${q.id}:original'),
                title: const Text('인쇄된 문제와 보기 확인'),
                children: [Image.memory(bytes, fit: BoxFit.contain)],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The key includes the question and region: an outstanding decode for a
/// previous question can never flash underneath another answer sheet.
class _DocumentRegion extends StatefulWidget {
  const _DocumentRegion({
    super.key,
    required this.paper,
    required this.region,
    required this.label,
  });
  final ExamDocument paper;
  final List<int> region;
  final String label;
  @override
  State<_DocumentRegion> createState() => _DocumentRegionState();
}

class _DocumentRegionState extends State<_DocumentRegion> {
  late Future<Uint8List> loading = render();
  Future<Uint8List> render() => HannFiles.render(widget.paper, widget.region);
  @override
  Widget build(BuildContext context) {
    final r = widget.region;
    final picker = _ZoomPicker.maybeOf(context);
    return FutureBuilder<Uint8List>(
      future: loading,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Column(
            children: [
              const Text('문제지를 읽을 수 없습니다. 다시 시도하거나 공식 원문을 확인해 주세요.'),
              TextButton(
                onPressed: () => setState(() => loading = render()),
                child: const Text('다시 시도'),
              ),
              TextButton(
                onPressed: () => _openExamSource(context, widget.paper),
                child: Text(widget.paper.imagesOnly ? '공식 기출문제 풀기' : '공식 자료실'),
              ),
            ],
          );
        }
        final bytes = snapshot.data;
        return AspectRatio(
          aspectRatio: (r[3] - r[1]) / (r[4] - r[2]),
          child: bytes == null
              ? const Center(child: CircularProgressIndicator())
              : Semantics(
                  button: true,
                  label: '${widget.label} 확대',
                  child: InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog.fullscreen(
                        child: Scaffold(
                          appBar: AppBar(title: Text(widget.label)),
                          bottomNavigationBar: picker?.bar(),
                          body: SafeArea(
                            child: SizedBox.expand(
                              child: InteractiveViewer(
                                maxScale: 8,
                                child: Image.memory(bytes, fit: BoxFit.contain),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                ),
        );
      },
    );
  }
}

Future<void> _openExamSource(BuildContext context, ExamDocument paper) async {
  try {
    await openSource(paper.source);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('공식 자료실을 열지 못했습니다.')));
    }
  }
}

class _HannEntry extends StatelessWidget {
  const _HannEntry({required this.controller});
  final StudyController controller;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: ListTile(
      leading: const Icon(Icons.download_for_offline_outlined, color: pine),
      title: const Text(
        '한능검 기출 추가',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: const Text('공식 문제지를 저장하면 앱에서 한 문제씩 풀 수 있어요.'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => HannLibrary(controller: controller),
        ),
      ),
    ),
  );
}

class _RestoreHann extends StatelessWidget {
  const _RestoreHann({required this.controller, required this.run});
  final StudyController controller;
  final Map run;
  @override
  Widget build(BuildContext context) {
    final missing = controller.missingHannRounds(run);
    if (missing.isEmpty) return const SizedBox.shrink();
    final level = run['profile'] == 'hann-basic' ? '기본' : '심화';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('이 기기에 없는 문제지 · $level ${missing.join("·")}회'),
        TextButton.icon(
          icon: const Icon(Icons.download_for_offline_outlined),
          label: const Text('빠진 문제지 추가'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => HannLibrary(
                controller: controller,
                initialLevel: level,
                priority: missing,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class HannLibrary extends StatefulWidget {
  const HannLibrary({
    super.key,
    required this.controller,
    this.papers,
    this.initialLevel,
    this.priority = const [],
  });
  final String? initialLevel;
  final List<int> priority;
  final List<HannPaper>? papers;
  final StudyController controller;
  @override
  State<HannLibrary> createState() => _HannLibraryState();
}

class _HannLibraryState extends State<HannLibrary> {
  late final catalog = widget.papers == null
      ? HannPaper.catalog()
      : Future.value(widget.papers!);
  StudyController get c => widget.controller;
  late String level =
      widget.initialLevel ?? (c.examTrack?['id'] == 'hann-basic' ? '기본' : '심화');
  String? pending;
  double? progress;
  String? failed;
  String? failure;

  Future<void> install(HannPaper paper, {required bool pick}) async {
    if (c.busy || pending != null) return;
    setState(() {
      pending = paper.examId;
      progress = null;
      failed = null;
    });
    try {
      final files = await HannFiles.open();
      await c.addHannPaper(
        paper,
        files,
        pick: pick,
        progress: (value) {
          if (mounted) setState(() => progress = value);
        },
      );
    } catch (e) {
      failed = paper.examId;
      failure = e is HannFileError
          ? e.message
          : paper.imagesOnly
          ? '제55회 기본의 공식 원본 JPG 50장을 한꺼번에 선택해 주세요.'
          : pick
          ? '파일을 읽지 못했습니다. 회차와 등급이 맞는 공식 문제지 PDF를 선택해 주세요.'
          : '다운로드하지 못했어요. 연결과 저장 공간을 확인하거나 공식 자료실에서 직접 받아 PDF를 선택해 주세요.';
    } finally {
      if (mounted) setState(() => pending = null);
    }
  }

  Future<void> remove(HannPaper paper) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${paper.name} 문제지를 삭제할까요?'),
        content: const Text(
          '이 기기에 저장한 문제지만 삭제합니다. 풀이 기록은 남으며, 다시 받으면 같은 문항을 복습할 수 있어요.',
        ),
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
    if (confirmed != true || !mounted) return;
    try {
      await c.removeHannPaper(paper, await HannFiles.open());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is HannFileError ? e.message : '삭제하지 못했어요. 다시 시도해 주세요.',
            ),
          ),
        );
      }
    }
  }

  Future<void> solve(HannPaper paper, bool timed) async {
    try {
      if (timed) {
        await c.startMock(
          c.bank.timedExams.firstWhere(
            (t) => t.questions.first.data['examId'] == paper.examId,
          ),
        );
      } else {
        await c.openPaper(
          c.bank.papers.firstWhere(
            (p) => p.first.data['examId'] == paper.examId,
          ),
        );
      }
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) =>
                timed ? TimedExamScreen(controller: c) : Reader(controller: c),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('풀이를 시작할 수 없습니다. 진행 중인 시험과 저장 공간을 확인해 주세요.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('한능검 기출 추가')),
    body: SafeArea(
      child: FutureBuilder<List<HannPaper>>(
        future: catalog,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('회차 목록을 열 수 없습니다.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final papers = snap.requireData
              .where((p) => p.level == level)
              .toList();
          if (widget.initialLevel == level && widget.priority.isNotEmpty) {
            papers.sort((a, b) {
              final first = widget.priority.contains(a.round);
              final second = widget.priority.contains(b.round);
              if (first == second) return b.round.compareTo(a.round);
              return first ? -1 : 1;
            });
          }
          return ListenableBuilder(
            listenable: c,
            builder: (context, _) {
              final count = papers.where(c.bank.hasHannPaper).length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final item in ['심화', '기본'])
                          ChoiceChip(
                            label: Text(item),
                            selected: item == level,
                            onSelected: pending != null
                                ? null
                                : (_) => setState(() => level = item),
                          ),
                        Text('저장 $count / ${papers.length}회분'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      key: ValueKey(level),
                      padding: const EdgeInsets.all(16),
                      itemCount: papers.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return const Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: Text(
                              '국사편찬위원회 문제지를 한 번 저장하면 오프라인으로 풀 수 있어요. 기본 55회는 원본 JPG 50장이 필요합니다. 저장한 회차는 랜덤 모의고사에도 포함됩니다.\n사진 등은 원저작자에게 권리가 있습니다. 원문은 이 기기에서만 사용하며 학습 백업에 포함되지 않습니다.',
                              style: TextStyle(height: 1.55, fontSize: 14),
                            ),
                          );
                        }
                        return card(papers[index - 1]);
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    ),
  );

  Widget card(HannPaper paper) {
    final saved = c.bank.hasHannPaper(paper);
    final loading = pending == paper.examId;
    final locked = c.busy || pending != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    paper.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (saved) const Icon(Icons.offline_pin, color: pine),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              "${paper.meta['examDate']} · 50문항 · ${paper.basic ? 70 : 80}분",
            ),
            const SizedBox(height: 12),
            if (loading) ...[
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 8),
              const Text('문제지 파일을 확인하고 있어요.'),
            ] else if (saved) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: locked ? null : () => solve(paper, false),
                    child: const Text('기출 풀기'),
                  ),
                  OutlinedButton(
                    onPressed: locked || c.activeMock != null
                        ? null
                        : () => solve(paper, true),
                    child: const Text('모의고사'),
                  ),
                ],
              ),
              if (c.activeMock != null)
                const Text('진행 중인 모의고사를 마치면 새 시험을 볼 수 있어요.'),
            ] else ...[
              if (paper.imagesOnly)
                const Text(
                  '공식 풀이에 공개된 원본 JPG 50장을 선택하세요. 파일명이나 선택 순서에 상관없이 문항 번호를 확인합니다.',
                ),
              FilledButton.icon(
                onPressed: locked
                    ? null
                    : () => install(paper, pick: paper.imagesOnly),
                icon: Icon(
                  paper.imagesOnly
                      ? Icons.photo_library_outlined
                      : Icons.download,
                ),
                label: Text(
                  paper.imagesOnly
                      ? '내 JPG 50장 선택'
                      : '문제지 받기 · ${(paper.size / 1000000).toStringAsFixed(1)} MB',
                ),
              ),
              if (failed == paper.examId)
                Text(
                  failure!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            Wrap(
              spacing: 12,
              children: [
                TextButton(
                  onPressed: () => _openExamSource(context, paper),
                  child: Text(paper.imagesOnly ? '공식 기출문제 풀기' : '공식 자료실'),
                ),
                if (!saved && !paper.imagesOnly)
                  TextButton(
                    onPressed: locked ? null : () => install(paper, pick: true),
                    child: const Text('내 PDF 선택'),
                  ),
                if (saved)
                  TextButton(
                    onPressed: locked ? null : () => remove(paper),
                    child: Text(paper.imagesOnly ? '이미지 삭제' : 'PDF 삭제'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HannBreakdown extends StatelessWidget {
  const _HannBreakdown({required this.bank, required this.result});
  final QuestionBank bank;
  final Map<String, dynamic> result;
  @override
  Widget build(BuildContext context) {
    final groups = <String, List<bool>>{};
    for (final id in result['ids'] as List) {
      final unit = bank.byId[id]?.data['unit'];
      if (unit is String) {
        (groups[unit] ??= []).add(result['results'][id]['correct'] == true);
      }
    }
    if (groups.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      title: const Text('시대별 정답률'),
      children: [
        for (final unit in HannPaper.eras.values)
          if (groups[unit] case final answers?)
            ListTile(
              title: Text(unit),
              subtitle: LinearProgressIndicator(
                value: answers.where((v) => v).length / answers.length,
              ),
              trailing: Text(
                '${answers.where((v) => v).length}/${answers.length}',
              ),
            ),
        if (groups.values.fold<int>(0, (n, g) => n + g.length) !=
            result['ids'].length)
          const Text('현재 기기에 있는 문제지만 집계했습니다.'),
      ],
    );
  }
}
