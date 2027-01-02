part of 'exam_guides.dart';

/// Read a single sitting on demand. Answer keys and retries always come from
/// PaperSheet, including multiple answers and gaps in the printed numbering.
class SevenPractice extends StatefulWidget {
  const SevenPractice({super.key, required this.guide});
  final ExamGuideData guide;

  @override
  State<SevenPractice> createState() => _SevenPracticeState();
}

class _SevenReading {
  _SevenReading(this.booklet, this.pdf);
  final ExamGuideData booklet;
  final PracticePdf? pdf;

  static Future<_SevenReading> load(
    ExamGuideData guide,
    AssetBundle bundle,
  ) async {
    final source = await bundle.loadString(
      'content/seven-reading/${guide['sevenKey']}.json',
      cache: false,
    );
    final sheet = jsonDecode(source) as ExamGuideData;
    final subject = sheet['subjects'][guide['subject']] as ExamGuideData;
    if (sheet['paperSha256'] != guide['paperSha256'] ||
        sheet['answerSha256'] != guide['answerSha256'] ||
        subject['items'].length != guide['subjects'][guide['subject']].length) {
      throw const FormatException('문제와 최종 정답의 회차가 다릅니다.');
    }
    final pdf = guide['agency'] == '서울특별시'
        ? PracticePdf({...subject, 'url': guide['paperUrl']})
        : null;
    return _SevenReading(subject, pdf);
  }

  Widget picture(Object ref, String label) {
    if (pdf case final local?) {
      final region = (ref as List).cast<int>();
      return _SevenLocalPicture(
        key: ValueKey(region.join('-')),
        pdf: local,
        region: region,
        label: label,
      );
    }
    final crop = (booklet['images'][ref] as List).cast<int>();
    final index = crop[0];
    final height = booklet['heights'][index] as int;
    final name = (booklet['sha'] as String).substring(0, 16);
    return _SevenZoom(
      label: label,
      child: AspectRatio(
        aspectRatio: 720 / crop[2],
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: 720,
              height: crop[2].toDouble(),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    top: -crop[1].toDouble(),
                    left: 0,
                    width: 720,
                    height: height.toDouble(),
                    child: Image.asset(
                      'content/images/seven/$name-$index.webp',
                      errorBuilder: (_, _, _) =>
                          const Center(child: Text('자료를 열지 못했어요.')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SevenPracticeState extends State<SevenPractice> {
  late Future<_SevenReading> reading = prepare();
  bool saved = false, opening = false, busy = false;
  String? message;
  Future<_SevenReading> prepare() async {
    final book = await _SevenReading.load(
      widget.guide,
      DefaultAssetBundle.of(context),
    );
    if (book.pdf case final pdf?) {
      try {
        final files = await ExamFiles.open();
        saved = await files.matches(files.file(pdf), pdf);
      } on Exception {
        saved = false;
      }
    }
    return book;
  }

  Future<void> pick(PracticePdf pdf) async {
    setState(() {
      message = null;
      busy = true;
    });
    try {
      final files = await ExamFiles.open();
      if (await files.install(pdf, pick: true, progress: (_) {})) {
        saved = opening = true;
      }
    } on Exception {
      message = '회차와 과목을 확인하고 편집하지 않은 공식 PDF를 선택해 주세요.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(PracticePdf pdf) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('저장한 문제지를 삭제할까요?'),
        content: Text('${pdf.name}\n앱에 저장한 사본만 삭제합니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => busy = true);
    try {
      final file = (await ExamFiles.open()).file(pdf);
      if (await file.exists()) await file.delete();
      saved = false;
      message = null;
    } on Exception {
      message = '사본을 삭제하지 못했어요.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_SevenReading>(
    future: reading,
    builder: (context, snapshot) {
      final book = snapshot.data;
      final pdf = book?.pdf;
      if (book != null && (pdf == null || opening)) {
        return PaperSheet(guide: {...widget.guide, 'reading': book});
      }
      return Scaffold(
        appBar: AppBar(title: Text(widget.guide['subject'])),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                widget.guide['exam'],
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              if (snapshot.hasError) ...[
                const Text('문제를 열지 못했어요. 목록으로 돌아가 답안지를 이용할 수 있어요.'),
                TextButton(
                  onPressed: () => setState(() => reading = prepare()),
                  child: const Text('다시 시도'),
                ),
              ] else if (pdf == null)
                const LinearProgressIndicator()
              else ...[
                Text(pdf.name),
                const SizedBox(height: 12),
                if (saved) ...[
                  const Text('이 기기에 저장한 원본을 확인했어요.'),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => setState(() => opening = true),
                    child: const Text('문제 풀기'),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => remove(pdf),
                    child: const Text('앱 사본 삭제'),
                  ),
                ] else ...[
                  const Text(
                    '서울시 공고에서 문제지 압축 파일을 받아 풀고 위 PDF를 선택하세요. 원본과 일치하면 이 기기에만 사본을 저장하고 문항별로 보여 줍니다.',
                  ),
                  _SourceLink('서울시 공식 문제지', pdf.source),
                  FilledButton(
                    onPressed: busy ? null : () => pick(pdf),
                    child: const Text('원본 PDF 선택'),
                  ),
                ],
                if (busy) const LinearProgressIndicator(),
                if (message != null) Text(message!),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _SevenIntro extends StatelessWidget {
  const _SevenIntro({required this.reading});
  final _SevenReading reading;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (reading.pdf == null)
        const _SourceLink(
          '출처 · 인사혁신처 기출문제',
          'https://www.data.go.kr/data/15168062/fileData.do',
        ),
      const Text('보기를 눌러 답을 고르고 그림은 눌러서 확대하세요. 화면을 닫으면 답안이 사라집니다.'),
      for (final id
          in reading.booklet['notice'] ??
              reading.booklet['instructions'] ??
              const [])
        reading.picture(id, '시험 유의사항'),
    ],
  );
}

class _SevenLocalPicture extends StatefulWidget {
  const _SevenLocalPicture({
    super.key,
    required this.pdf,
    required this.region,
    required this.label,
  });
  final PracticePdf pdf;
  final List<int> region;
  final String label;
  @override
  State<_SevenLocalPicture> createState() => _SevenLocalPictureState();
}

class _SevenLocalPictureState extends State<_SevenLocalPicture> {
  late Future<Uint8List> image = render();
  Future<Uint8List> render() => ExamFiles.render(widget.pdf, widget.region);
  @override
  Widget build(BuildContext context) {
    final r = widget.region;
    return AspectRatio(
      aspectRatio: (r[3] - r[1]) / (r[4] - r[2]),
      child: FutureBuilder<Uint8List>(
        future: image,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => image = render()),
                child: const Text('원본 다시 읽기'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _SevenZoom(
            label: widget.label,
            child: Image.memory(snapshot.data!),
          );
        },
      ),
    );
  }
}

class _SevenZoom extends StatelessWidget {
  const _SevenZoom({required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label 확대',
    button: true,
    child: GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(label)),
            body: SafeArea(
              child: InteractiveViewer(
                maxScale: 8,
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
      child: child,
    ),
  );
}

class _SevenQuestion extends StatelessWidget {
  const _SevenQuestion({
    super.key,
    required this.paper,
    required this.guide,
    required this.question,
    required this.selected,
    required this.graded,
    required this.correct,
    required this.onChoose,
  });
  final _SevenReading paper;
  final ExamGuideData guide, question;
  final int? selected;
  final bool graded, correct;
  final ValueChanged<int> onChoose;

  List<Widget> prompt(BuildContext context, String text) {
    final pieces = text.split(RegExp('[⟦⟧]'));
    return [
      for (final (i, value) in pieces.indexed)
        if (value.trim().isNotEmpty)
          if (i.isEven)
            Text(
              value.trim(),
              style: const TextStyle(fontSize: 17, height: 1.6),
            )
          else
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              padding: const EdgeInsets.all(12),
              child: Text(
                value,
                style: const TextStyle(fontSize: 16, height: 1.6),
              ),
            ),
    ];
  }

  Widget option(BuildContext context, int i, String? text) {
    final colors = Theme.of(context).colorScheme;
    final picked = selected == i;
    final accepted =
        graded &&
        switch (question['answer']) {
          final List answers => answers.contains(i),
          final answer => answer == i,
        };
    final wrong = graded && picked && !accepted;
    final highlight = accepted || picked;
    final accent = wrong ? colors.error : colors.primary;
    final label = '①②③④⑤'[i - 1];
    final body = <Widget>[
      Text(
        label,
        style: TextStyle(fontSize: 18, color: highlight ? accent : null),
      ),
      if (text != null) ...[
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 16, height: 1.55)),
        ),
      ],
      if (accepted || wrong) ...[
        const SizedBox(width: 4),
        Icon(
          accepted ? Icons.check_circle_outline : Icons.cancel_outlined,
          size: 18,
          color: accent,
          semanticLabel: accepted ? '정답' : '선택한 오답',
        ),
      ],
    ];
    return Semantics(
      selected: picked,
      button: true,
      label: '$i번 보기',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Material(
          color: wrong
              ? colors.errorContainer
              : highlight
              ? colors.primaryContainer
              : colors.surface,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: highlight ? accent : colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            key: ValueKey('answer-${question['number']}-$i'),
            borderRadius: BorderRadius.circular(12),
            onTap: graded ? null : () => onChoose(i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Row(
                mainAxisSize: text == null
                    ? MainAxisSize.min
                    : MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: body,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final number = question['number'] as int;
    final row = paper.booklet['items'][number - 1] as ExamGuideData;
    final options = row['options'] as List?;
    final summary = question['summary'] as String?;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Text(
            graded
                ? "$number번 · ${correct ? '정답' : '오답'}"
                : "$number번 · ${row['page']}쪽",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (row['shared'] != null) ...[
            const Text('공통 지문'),
            for (final id in row['shared']) paper.picture(id, '$number번 공통 지문'),
          ],
          if (row['stem'] case final String stem) ...prompt(context, stem),
          if (row['region'] case final List region)
            paper.picture(region, '$number번 문제지'),
          for (final id in row['art'] ?? const [])
            paper.picture(id, '$number번 자료'),
          const SizedBox(height: 8),
          if (options != null)
            for (final (i, text) in options.indexed)
              option(context, i + 1, text)
          else
            Wrap(
              spacing: 8,
              children: [
                for (var i = 1; i <= guide['choices']; i++)
                  option(context, i, null),
              ],
            ),
          if (graded) ...[
            const SizedBox(height: 8),
            Text(
              "내 답 ${selected ?? '미응답'} · ${guideAnswerLabel(question['answer'])}",
            ),
            if (question['reason'] case final String reason)
              Text('해설 검토 중 · $reason'),
            if (summary != null)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: Text("해설 · ${question['topic']}"),
                children: [
                  const Text('공:부 자체 해설 · 전문 감수 전'),
                  Text(summary, style: const TextStyle(height: 1.5)),
                  ..._choiceNotes(question['notes']),
                  for (final id in question['sources'])
                    _SourceLink(
                      guide['sources'][id]['label'],
                      guide['sources'][id]['url'],
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
