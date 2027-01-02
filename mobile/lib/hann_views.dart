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
  'hann-57-advanced-39':
      '화면에는 한성 전기 회사가 전차 운행과 관련해 시민에게 알린 주의 사항이 세로로 적혀 있습니다.',
  'hann-60-advanced-32': '태블릿 속 옛 사진에는 왼쪽에 황궁우, 오른쪽에 환구단이 표시되어 있습니다.',
};

Widget _questionStem(Question q) {
  final paper = q.hannPaper;
  if (q.forecast && q.data['circuit'] is List) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperHtml(q.presentation.stem),
        _CircuitView(q.data['circuit'] as List),
      ],
    );
  }
  if (paper == null) return PaperHtml(q.presentation.stem);
  final negative = q.prompt.indexOf('않은');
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
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text.rich(
          negative < 0
              ? TextSpan(text: q.prompt)
              : TextSpan(
                  children: [
                    TextSpan(text: q.prompt.substring(0, negative)),
                    const TextSpan(
                      text: '않은',
                      style: TextStyle(decoration: TextDecoration.underline),
                    ),
                    TextSpan(text: q.prompt.substring(negative + 2)),
                  ],
                ),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.5,
          ),
        ),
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
    final cropped = paper.assets != null && layout.hasMaterial;
    final origin = cropped ? layout.start : 0;
    final width = box[3] - box[1];
    final height =
        (cropped && !layout.hasTiles ? layout.end : box[4] - box[2]) - origin;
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
                    h == height ? 0 : 2 * (t - origin) / (height - h) - 1,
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

          if (!prompt && layout.hasTiles) {
            final [l, t, r, b] = layout.lines[widget.index].single;
            final title = '${widget.index}번 보기';
            return Column(
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: 210,
                      maxWidth: 360,
                    ),
                    child: clip(l, t, r, b),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '${widget.index}번',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      tooltip: '$title 확대',
                      icon: const Icon(Icons.zoom_in),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog.fullscreen(
                          child: Scaffold(
                            appBar: AppBar(title: Text(title)),
                            bottomNavigationBar: picker?.bar(),
                            body: SafeArea(
                              child: SizedBox.expand(
                                child: InteractiveViewer(
                                  maxScale: 8,
                                  child: Center(child: clip(l, t, r, b)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          }

          final size = MediaQuery.textScalerOf(context).scale(18);
          Widget printed(List<List<int>> lines) => LayoutBuilder(
            builder: (context, c) {
              final pieces = <Widget>[];
              for (final line in lines) {
                final top = line[1], bottom = line[3];
                final scale = size / 21;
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
                spacing: 4,
                children: pieces,
              );
            },
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (layout.hasMaterial)
                Semantics(
                  button: true,
                  label: cropped ? '자료 확대' : '전체 원문 확대',
                  child: InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog.fullscreen(
                        child: Scaffold(
                          appBar: AppBar(
                            title: Text('${paper.name} ${q.data['number']}번'),
                          ),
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
                    child: clip(
                      0,
                      layout.start,
                      width,
                      layout.end,
                      key: ValueKey('${q.id}:material'),
                    ),
                  ),
                ),
              if (layout.passage.isNotEmpty)
                ExpansionTile(
                  key: ValueKey('${q.id}:passage'),
                  title: const Text('자료 크게 읽기'),
                  leading: const Icon(Icons.format_size),
                  childrenPadding: const EdgeInsets.only(bottom: 10),
                  children: [
                    Semantics(
                      label: '문제 자료 확대',
                      // Only the enlarged reading copy uses high contrast.
                      // Always keep the full-colour facsimile above it.
                      child: ColoredBox(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: ColorFiltered(
                            colorFilter: const ColorFilter.matrix([
                              .48,
                              .95,
                              .18,
                              0,
                              -60,
                              .48,
                              .95,
                              .18,
                              0,
                              -60,
                              .48,
                              .95,
                              .18,
                              0,
                              -60,
                              0,
                              0,
                              0,
                              1,
                              0,
                            ]),
                            child: printed(layout.passage),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              if (cropped)
                TextButton.icon(
                  onPressed: () => _openExamSource(context, paper),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('공식 문제지 원문'),
                )
              else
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
  Widget build(BuildContext context) => controller.bank.hasBundledHistory
      ? ListTile(
          leading: const Icon(Icons.manage_search, color: pine),
          title: const Text('한능검 해설 검색'),
          subtitle: const Text('심화 25회분과 기본 15회분을 오프라인에서 풀 수 있어요.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => HannNotes(bank: controller.bank),
            ),
          ),
        )
      : Card(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: ListTile(
            leading: const Icon(
              Icons.download_for_offline_outlined,
              color: pine,
            ),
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
    return _HannRecovery(controller: controller, missing: {level: missing});
  }
}

class _HannRecovery extends StatelessWidget {
  const _HannRecovery({required this.controller, required this.missing});
  final StudyController controller;
  final Map<String, List<int>> missing;
  static void open(
    BuildContext context,
    StudyController controller,
    MapEntry<String, List<int>> item,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HannLibrary(
          controller: controller,
          initialLevel: item.key,
          priority: item.value,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final item in missing.entries) ...[
        Text('이 기기에 없는 문제지 · ${item.key} ${item.value.join("·")}회'),
        TextButton.icon(
          icon: const Icon(Icons.download_for_offline_outlined),
          label: Text(missing.length > 1 ? '${item.key} 문제지 추가' : '빠진 문제지 추가'),
          onPressed: controller.busy
              ? null
              : () => open(context, controller, item),
        ),
      ],
    ],
  );
}

class HannLibrary extends StatefulWidget {
  const HannLibrary({
    super.key,
    required this.controller,
    this.papers,
    this.files,
    this.initialLevel,
    this.priority = const [],
    this.setup = false,
  });
  final bool setup;
  final String? initialLevel;
  final List<int> priority;
  final List<HannPaper>? papers;
  final HannFiles? files;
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
      widget.initialLevel ??
      (c.state['settings']['trackId'] == 'hann-basic' ? '기본' : '심화');
  String? pending;
  double? progress;
  String? failed;
  String? failure;

  HannFiles? imageFiles;
  @override
  void dispose() {
    imageFiles?.clearPickedImages();
    super.dispose();
  }

  List<HannPaper> remaining = const [];
  int total = 0;
  bool stopping = false;

  Future<void> importPdfs(List<HannPaper> papers) async {
    if (pending != null || c.busy) return;
    setState(() {
      pending = 'local';
      progress = null;
    });
    String? message;
    try {
      final result = await c.importHannPdfs(
        papers,
        widget.files ?? await HannFiles.open(),
        checked: (done, all) {
          if (mounted) setState(() => progress = done / all);
        },
      );
      if (result != null) {
        message = '$level ${result.added.length}회분 저장';
        if (result.skipped > 0) {
          message +=
              ' · ${result.skipped}개 건너뜀\n이미 저장했거나 읽지 못한 파일이에요. 등급과 공식 문제지 원본인지 확인해 주세요.';
        }
      }
    } catch (_) {
      message = '공식 문제지 PDF를 한 번에 37개까지 선택해 주세요. 파일과 저장 공간도 확인해 주세요.';
    } finally {
      if (mounted) {
        setState(() {
          pending = null;
          progress = null;
          remaining = remaining.where((p) => !c.bank.hasHannPaper(p)).toList();
          if (papers.any((p) => p.examId == failed && c.bank.hasHannPaper(p))) {
            failed = null;
            failure = null;
          }
        });
        if (message != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
    }
  }

  Future<void> chooseGroup(List<HannPaper> papers) async {
    final selected = await Navigator.push<List<HannPaper>>(
      context,
      MaterialPageRoute(
        builder: (_) => _HannGroup(
          papers,
          widget.initialLevel == level ? widget.priority : const [],
        ),
      ),
    );
    if (!mounted || selected == null || selected.isEmpty) return;
    await downloadGroup(selected);
  }

  Future<void> downloadGroup(List<HannPaper> selected) async {
    if (pending != null || c.busy) return;
    final queue = selected
        .where((p) => !p.imagesOnly && !c.bank.hasHannPaper(p))
        .toList();
    if (queue.isEmpty) {
      setState(() => remaining = const []);
      return;
    }
    setState(() {
      remaining = queue;
      total = queue.length;
      stopping = false;
      pending = queue.first.examId;
      progress = null;
      failed = null;
      failure = null;
    });
    try {
      final files = widget.files ?? await HannFiles.open();
      while (mounted && queue.isNotEmpty && !stopping) {
        final p = queue.first;
        setState(() {
          pending = p.examId;
          progress = null;
        });
        await c.addHannPaper(
          p,
          files,
          pick: false,
          progress: (v) {
            if (mounted) setState(() => progress = v);
          },
        );
        if (!c.bank.hasHannPaper(p)) break;
        queue.removeAt(0);
      }
    } catch (e) {
      failed = queue.first.examId;
      failure = e is HannFileError
          ? e.message
          : '연결과 저장 공간을 확인하거나 PDF를 직접 선택해 주세요.';
    } finally {
      if (mounted) {
        setState(() {
          total = 0;
          pending = null;
          stopping = false;
        });
        if (queue.isEmpty) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('선택한 문제지를 모두 저장했어요.')));
        }
      }
    }
  }

  Widget groupStatus() {
    final current = remaining.first;
    final active = total > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (active)
            LinearProgressIndicator(
              value: (total - remaining.length + (progress ?? 0)) / total,
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  active
                      ? '${current.name} · ${total - remaining.length + 1}/$total'
                      : "${failed == current.examId ? '저장 실패 · ' : ''}${current.name}부터 ${remaining.length}회분 남음",
                ),
              ),
              if (active)
                TextButton(
                  onPressed: stopping
                      ? null
                      : () => setState(() => stopping = true),
                  child: Text(stopping ? '저장 후 중단' : '이번 회차까지만'),
                )
              else ...[
                TextButton(
                  onPressed: c.busy || pending != null
                      ? null
                      : () => downloadGroup(remaining),
                  child: const Text('이어 받기'),
                ),
                IconButton(
                  onPressed: () => setState(() => remaining = const []),
                  tooltip: '선택 목록 닫기',
                  icon: const Icon(Icons.close),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> install(HannPaper paper, {required bool pick}) async {
    if (c.busy || pending != null) return;
    setState(() {
      pending = paper.examId;
      progress = null;
      failed = null;
    });
    try {
      final files =
          (paper.imagesOnly ? imageFiles : null) ??
          widget.files ??
          await HannFiles.open();
      if (paper.imagesOnly) imageFiles = files;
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
          ? '제55회 기본의 원본 JPG를 50장 이내에서 나눠 선택해 주세요.'
          : pick
          ? '파일을 읽지 못했습니다. 회차와 등급이 맞는 공식 문제지 PDF를 선택해 주세요.'
          : '다운로드하지 못했어요. 연결과 저장 공간을 확인하거나 공식 자료실에서 직접 받아 PDF를 선택해 주세요.';
    } finally {
      if (mounted) {
        setState(() {
          pending = null;
          remaining = remaining.where((p) => !c.bank.hasHannPaper(p)).toList();
        });
      }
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
      await c.removeHannPaper(paper, widget.files ?? await HannFiles.open());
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
    appBar: AppBar(
      title: const Text('한능검 기출 추가'),
      actions: [
        IconButton(
          tooltip: '한능검 해설 검색',
          icon: const Icon(Icons.manage_search),
          onPressed: () => showNotes(),
        ),
      ],
    ),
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
              final available = papers
                  .where((p) => !p.imagesOnly && !c.bank.hasHannPaper(p))
                  .toList();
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
                                : (_) => setState(() {
                                    if (level != item) remaining = const [];
                                    level = item;
                                  }),
                          ),
                        Text('저장 $count / ${papers.length}회분'),
                        if (available.isNotEmpty && remaining.isEmpty)
                          TextButton(
                            onPressed: c.busy || pending != null
                                ? null
                                : () => chooseGroup(available),
                            child: const Text('여러 회차 받기'),
                          ),
                      ],
                    ),
                  ),
                  if (pending == 'local')
                    LinearProgressIndicator(
                      value: progress,
                      semanticsLabel: '문제지 확인 중',
                    ),
                  if (remaining.isNotEmpty) groupStatus(),
                  Expanded(
                    child: ListView.builder(
                      key: ValueKey(level),
                      padding: const EdgeInsets.all(16),
                      itemCount: papers.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (available.isNotEmpty)
                                OutlinedButton.icon(
                                  onPressed: c.busy || pending != null
                                      ? null
                                      : () => importPdfs(available),
                                  icon: const Icon(Icons.folder_open),
                                  label: Text(
                                    pending == 'local'
                                        ? '문제지 확인 중…'
                                        : '기기에서 $level PDF 여러 개 선택',
                                  ),
                                ),
                              const Padding(
                                padding: EdgeInsets.only(bottom: 16),
                                child: Text(
                                  '저장한 문제지는 오프라인 풀이와 랜덤 모의고사에 쓸 수 있어요. 기본 55회는 원본 JPG 50장을 선택하세요.\n사진 등은 원저작자에게 권리가 있습니다. 원문은 이 기기에서만 사용하며 학습 백업에 포함되지 않습니다.',
                                  style: TextStyle(height: 1.55, fontSize: 14),
                                ),
                              ),
                            ],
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

  void showNotes([HannPaper? paper]) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HannNotes(bank: c.bank, paper: paper),
      ),
    );
  }

  Widget card(HannPaper paper) {
    final saved = c.bank.hasHannPaper(paper);
    final missing = paper.imagesOnly ? imageFiles?.missingImages(paper) : null;
    final partial = missing != null && missing.length < 50;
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
            ] else if (saved && widget.setup) ...[
              FilledButton(
                onPressed: locked
                    ? null
                    : () => Navigator.pop<String>(context, paper.profile),
                child: Text('한능검 ${paper.level} 선택'),
              ),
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
              if (paper.imagesOnly) ...[
                const Text(
                  '공식 원본 JPG 50장을 한 번에 또는 나눠 선택하세요. 순서는 상관없어요. 50장이 모이기 전에 이 화면을 닫으면 선택이 사라집니다.',
                ),
                if (partial) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: (50 - missing.length) / 50),
                  Text('원본 ${50 - missing.length}/50장 확인'),
                  if (missing.isNotEmpty)
                    SelectableText('남은 번호 · ${missing.join(", ")}'),
                  TextButton(
                    onPressed: locked
                        ? null
                        : () => setState(() {
                            imageFiles?.clearPickedImages();
                            failed = null;
                          }),
                    child: const Text('JPG 선택 초기화'),
                  ),
                ],
              ],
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
                      ? (partial ? '원본 JPG 추가 선택' : '내 JPG 선택')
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
                TextButton(
                  onPressed: locked ? null : () => showNotes(paper),
                  child: const Text('정답·해설 보기'),
                ),
                if (!saved && !paper.imagesOnly)
                  TextButton(
                    onPressed: locked ? null : () => install(paper, pick: true),
                    child: const Text('내 PDF 선택'),
                  ),
                if (saved && !c.bank.hasBundledHistory)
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
    var credits = 0;
    for (final id in result['ids'] as List) {
      final question = bank.byId[id];
      if (question == null || question.revision != result['revisions'][id]) {
        continue;
      }
      if (question.autoCredit) {
        credits++;
        continue;
      }
      final unit = question.data['unit'];
      if (unit is String) {
        (groups[unit] ??= []).add(result['results'][id]['correct'] == true);
      }
    }
    return HannEraReport(
      groups: groups,
      credits: credits,
      total: result['ids'].length as int,
    );
  }
}

/// Only unsaved PDFs appear. An image-only paper still uses the local picker.
class _HannGroup extends StatefulWidget {
  const _HannGroup(this.papers, this.priority);
  final List<HannPaper> papers;
  final List<int> priority;
  @override
  State<_HannGroup> createState() => _HannGroupState();
}

class _HannGroupState extends State<_HannGroup> {
  late final priority = widget.papers
      .where((p) => widget.priority.contains(p.round))
      .toSet();
  late final recent =
      (widget.papers.toList()..sort((a, b) => b.round.compareTo(a.round))).take(
        3,
      );
  late final selected = priority.isEmpty ? recent.toSet() : {...priority};

  void choose(Iterable<HannPaper> papers) => setState(() {
    selected
      ..clear()
      ..addAll(papers);
  });

  @override
  Widget build(BuildContext context) {
    final mb = selected.fold<int>(0, (sum, p) => sum + p.size) / 1000000;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.papers.first.level} 문제지 선택')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const Text(
              '국사편찬위원회에서 선택한 PDF를 한 회씩 받습니다. 데이터 요금이 발생할 수 있어요. 이미 저장한 회차는 제외했어요.',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                if (priority.isNotEmpty)
                  ActionChip(
                    onPressed: () => choose(priority),
                    label: const Text('이어 풀기에 필요'),
                  ),
                if (widget.papers.length > 3)
                  ActionChip(
                    onPressed: () => choose(recent),
                    label: const Text('최신 3회'),
                  ),
                ActionChip(
                  onPressed: () => choose(widget.papers),
                  label: const Text('전체 선택'),
                ),
                ActionChip(
                  onPressed: () => choose(const []),
                  label: const Text('선택 해제'),
                ),
              ],
            ),
            for (final paper in widget.papers)
              CheckboxListTile(
                key: ValueKey('select-${paper.examId}'),
                value: selected.contains(paper),
                title: Text(paper.name),
                subtitle: Text(
                  "${paper.meta['examDate']} · ${(paper.size / 1000000).toStringAsFixed(1)} MB",
                ),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    selected.add(paper);
                  } else {
                    selected.remove(paper);
                  }
                }),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            key: const ValueKey('download-selected'),
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(
                    context,
                    widget.papers.where(selected.contains).toList(),
                  ),
            child: Text(
              '${selected.length}회분 받기 · ${mb.toStringAsFixed(1)} MB',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
