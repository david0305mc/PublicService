part of 'exam_guides.dart';

// Only enable sheets whose final keys have been checked against the originals.
const paperIds = {
  'police2const',
  'police2criminal',
  'police2science',
  'firetheory',
  'firelaw',
  'fireadmin',
  'emergency',
  'hann79',
  'hannbasic79',
  'hann78',
  'hann77',
  'hannbasic77',
  'postal',
  'deposit',
  'insurance',
  'postcomputer',
  'kma9intro',
  'kma9forecast',
  'kma7dynamics',
  'kma7forecast',
  'kma7physical',
  'biology',
  'graduate-archplan',
  'graduate-archstructure',
  'graduate-civil',
  'graduate-cultivation',
  'graduate-drawing',
  'graduate-electricalmachines',
  'graduate-electricaltheory',
  'graduate-machines',
  'graduate-physics',
  'graduate-survey',
  'localfinance',
};

class PaperButtons extends StatelessWidget {
  const PaperButtons({super.key, required this.guide});
  final ExamGuideData guide;

  @override
  Widget build(BuildContext context) {
    final dual = guide['publicNumbers'] != null;
    return Wrap(
      spacing: 8,
      children: [
        if (guide['sevenKey'] != null)
          FilledButton.tonalIcon(
            icon: const Icon(Icons.menu_book_outlined),
            label: Text(guide['agency'] == '서울특별시' ? 'PDF로 풀기' : '바로 풀기'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => SevenPractice(guide: guide),
              ),
            ),
          ),
        for (final public in [if (dual) true, false])
          FilledButton.icon(
            icon: const Icon(Icons.edit_note),
            label: Text(dual ? (public ? '공채 답안지' : '경채 답안지') : '답안지 작성'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => PaperSheet(guide: guide, public: public),
              ),
            ),
          ),
      ],
    );
  }
}

/// The number stays apart so that wrapped lines keep their left edge.
List<Widget> _choiceNotes(List? notes) => [
  for (final (i, note) in (notes ?? const []).indexed)
    Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('①②③④⑤'[i], style: const TextStyle(height: 1.5)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(note as String, style: const TextStyle(height: 1.5)),
          ),
        ],
      ),
    ),
];

class PaperSheet extends StatefulWidget {
  const PaperSheet({super.key, required this.guide, this.public = false})
    : _retry = null;
  const PaperSheet._retrying(this.guide, this.public, this._retry);

  final List<int>? _retry;
  final ExamGuideData guide;
  final bool public;
  @override
  State<PaperSheet> createState() => _PaperSheetState();
}

class _PaperSheetState extends State<PaperSheet> {
  ExamGuideData get guide => widget.guide;
  late final _SevenReading? reading = guide['reading'];
  late final items = (guide['items'] as List).cast<ExamGuideData>();
  late final pending = (guide['pending'] as List).cast<ExamGuideData>();
  late final excluded = pending.where((h) => h['officialAnswer'] == null);
  late final byNumber = {
    for (final q in items) q['number'] as int: q,
    for (final h in pending)
      if (h['officialAnswer'] != null)
        h['number'] as int: <String, dynamic>{
          ...h,
          'answer': h['officialAnswer'],
        },
  };
  late final paperNumbers = widget.public
      ? (guide['publicNumbers'] as List).cast<int>()
      : (byNumber.keys.toList()..sort());
  late final numbers = widget._retry ?? paperNumbers;
  final answers = <int, int>{};
  final scroll = ScrollController();
  bool submitted = false;
  bool mistakes = false;
  // Snapshot the skipped numbers. Answering must not move the following rows.
  List<int>? blanks;
  List<int> get skippedNumbers => numbers
      .where((n) => !answers.containsKey(n) && byNumber[n]!['answer'] != '*')
      .toList();
  bool get basic => (guide['subject'] as String).endsWith('기본');
  Widget report() {
    final eras = guide['hannEras'] as String?;
    if (eras == null) return const SizedBox.shrink();
    final groups = <String, List<bool>>{};
    var credits = 0;
    for (final n in numbers) {
      if (byNumber[n]!['answer'] == '*') {
        credits++;
        continue;
      }
      final era = HannPaper.eras[eras[n - 1]]!;
      (groups[era] ??= []).add(correct(n));
    }
    return HannEraReport(
      groups: groups,
      credits: credits,
      total: numbers.length,
    );
  }

  bool get history => guide['agency'] == '국사편찬위원회';
  int weight(int n) => history
      ? byNumber[n]!['points'] as int? ??
            int.parse(
              RegExp(r'([123])점$').firstMatch(
                (byNumber[n]!['summary'] as String).split('\n').first,
              )![1]!,
            )
      : 1;
  bool correct(int n) => switch (byNumber[n]!['answer']) {
    '*' => true,
    final List accepted => accepted.contains(answers[n]),
    final answer => answers[n] == answer,
  };

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final skipped = skippedNumbers.length;
    if (skipped > 0 &&
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text('미응답 $skipped문항'),
                content: const Text('빈칸은 오답으로 처리합니다. 채점할까요?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('계속 풀기'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('제출'),
                  ),
                ],
              ),
            ) !=
            true) {
      return;
    }
    if (!mounted) return;
    scroll.jumpTo(0);
    setState(() {
      blanks = null;
      submitted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final wrong = submitted
        ? numbers.where((n) => !correct(n)).toList()
        : const <int>[];
    final visible = mistakes ? wrong : blanks ?? numbers;
    final retrying = widget._retry != null;
    final right = numbers.where(correct);
    final requiredAnswers = numbers
        .where((n) => byNumber[n]!['answer'] != '*')
        .length;
    final points = history && submitted
        ? right.map(weight).fold<int>(0, (a, b) => a + b)
        : 0;
    final score = history ? ' · $points점' : '';
    final track = guide['publicNumbers'] == null
        ? ''
        : (widget.public ? '공채 ' : '경채 ');
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "$track${guide['subject']} ${retrying
              ? '오답 연습'
              : reading != null
              ? '기출 풀기'
              : '답안지'}",
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    submitted
                        ? '정답 ${right.length}/${numbers.length}$score'
                        : '응답 ${answers.length}/$requiredAnswers',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (history && submitted)
                    Text(
                      points < 60
                          ? hannGrade(points, basic: basic)
                          : '예상 ${hannGrade(points, basic: basic)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: visible.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(guide['exam']),
                        if (history && submitted) report(),
                        if (retrying)
                          Text(
                            '틀리거나 건너뛴 ${numbers.length}문항만 채점합니다. 뒤로 가면 처음 결과를 볼 수 있어요.',
                          ),
                        if (blanks != null)
                          Text(
                            retrying
                                ? '미응답으로 모은 ${blanks!.length}문항 · 오답 연습 전체를 채점합니다.'
                                : '미응답으로 모은 ${blanks!.length}문항 · 전체 답안 기준으로 채점합니다.',
                          ),
                        if (history &&
                            guide['paperUrl'] == null &&
                            guide['links'] != null)
                          _SourceLink('공식 문제지', guide['links'][0]['url']),
                        if (guide['location'] case final String location)
                          Text('시험문제/정답 → 문제/정답 안내에서 열어 주세요.\n$location'),
                        if (guide['paperUrl'] != null)
                          Wrap(
                            children: [
                              _SourceLink(
                                guide['keyUrl'] == guide['paperUrl']
                                    ? '문제지·정답 공고'
                                    : '공식 문제지',
                                guide['paperUrl'],
                              ),
                              if (guide['readingCopyUrl'] != null)
                                _SourceLink('열람본', guide['readingCopyUrl']),
                              if (guide['keyUrl'] != guide['paperUrl'])
                                _SourceLink('정답 공고', guide['keyUrl']),
                              if (guide['reviewUrl'] != null)
                                _SourceLink('이의 심사 결과', guide['reviewUrl']),
                            ],
                          ),
                        if (!retrying && guide['autoCredit'] == true)
                          const Text('42번은 문항 오류로 전원 정답 처리합니다.'),
                        if (reading case final reading?)
                          _SevenIntro(reading: reading)
                        else
                          const Text(
                            '공식 문제지의 번호에 맞춰 답을 선택하세요. 화면을 닫으면 답안이 사라집니다.',
                          ),
                        if (excluded.isNotEmpty)
                          Text(
                            "정답이 없는 ${excluded.map((q) => q['number']).join('·')}번은 채점에서 제외합니다.",
                          ),
                        if (visible.isEmpty) const Text('모두 맞혔습니다.'),
                      ],
                    );
                  }
                  final n = visible[index - 1];
                  final q = byNumber[n]!;
                  final label =
                      "${widget.public ? paperNumbers.indexOf(n) + 1 : n}번";
                  final notes = q['notes'] as List?;
                  if (reading case final paper?) {
                    return _SevenQuestion(
                      key: ValueKey(n),
                      paper: paper,
                      guide: guide,
                      question: q,
                      selected: answers[n],
                      graded: submitted,
                      correct: correct(n),
                      onChoose: (i) => setState(() {
                        if (answers[n] == i) {
                          answers.remove(n);
                        } else {
                          answers[n] = i;
                        }
                      }),
                    );
                  }
                  if (q['answer'] == '*') {
                    return ListTile(
                      title: Text('$label · 전원 정답'),
                      subtitle: !submitted || q['summary'] == null
                          ? null
                          : notes == null
                          ? Text(q['summary'])
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(q['summary']),
                                ..._choiceNotes(notes),
                              ],
                            ),
                    );
                  }
                  if (submitted && q['summary'] == null) {
                    return ListTile(
                      title: Text("$label · ${correct(n) ? '정답' : '오답'}"),
                      subtitle: Text(
                        "내 답 ${answers[n] ?? '미응답'} · ${guideAnswerLabel(q['answer'])}${q['reason'] == null ? '' : '\n해설 검토 중 · ${q["reason"]}'}",
                      ),
                    );
                  }
                  if (submitted) {
                    return ExpansionTile(
                      key: ValueKey(n),
                      title: Text("$label · ${correct(n) ? '정답' : '오답'}"),
                      subtitle: Text(
                        "내 답 ${answers[n] ?? '미응답'} · ${guideAnswerLabel(q['answer'])}${q['reason'] == null ? '' : '\n해설 검토 중 · ${q["reason"]}'}",
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      childrenPadding: notes == null
                          ? null
                          : const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      children: [
                        Text(q['topic']),
                        const Text('공:부 자체 해설 · 전문 감수 전'),
                        Text(q['summary']),
                        ..._choiceNotes(notes),
                        for (final id in q['sources'])
                          _SourceLink(
                            guide['sources'][id]['label'],
                            guide['sources'][id]['url'],
                          ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      SizedBox(width: 48, child: Text(label)),
                      Expanded(
                        child: Wrap(
                          spacing: 4,
                          children: [
                            for (
                              var i = 1;
                              i <=
                                  (notes?.length ??
                                      guide['choices'] as int? ??
                                      (items.first['notes'] as List).length);
                              i++
                            )
                              ChoiceChip(
                                key: ValueKey('answer-$n-$i'),
                                label: Text('$i'),
                                showCheckmark: false,
                                selected: answers[n] == i,
                                onSelected: (selected) => setState(() {
                                  if (selected) {
                                    answers[n] = i;
                                  } else {
                                    answers.remove(n);
                                  }
                                }),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (!submitted)
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (blanks != null ||
                      (answers.isNotEmpty && skippedNumbers.isNotEmpty))
                    TextButton(
                      onPressed: () {
                        scroll.jumpTo(0);
                        setState(
                          () => blanks = blanks == null ? skippedNumbers : null,
                        );
                      },
                      child: Text(blanks == null ? '미응답 모아보기' : '전체 답안 보기'),
                    ),
                  FilledButton(
                    onPressed: answers.isEmpty ? null : submit,
                    child: const Text('채점하기'),
                  ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () {
                      scroll.jumpTo(0);
                      setState(() => mistakes = !mistakes);
                    },
                    child: Text(mistakes ? '전체 보기' : '오답만 보기'),
                  ),
                  if (!history && !retrying && wrong.isNotEmpty)
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              PaperSheet._retrying(guide, widget.public, wrong),
                        ),
                      ),
                      child: const Text('오답 다시 풀기'),
                    ),
                  FilledButton(
                    onPressed: () {
                      scroll.jumpTo(0);
                      setState(() {
                        submitted = false;
                        mistakes = false;
                        answers.clear();
                      });
                    },
                    child: const Text('다시 풀기'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The separate answer sheet and timed practice share the same rules.
class HannEraReport extends StatelessWidget {
  const HannEraReport({
    super.key,
    required this.groups,
    required this.credits,
    required this.total,
  });
  final Map<String, List<bool>> groups;
  final int credits;
  final int total;
  @override
  Widget build(BuildContext context) {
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
        if (credits > 0) Text('전원 정답 $credits문항은 점수에 반영하고 시대별 정답률에서는 제외했습니다.'),
        if (groups.values.fold<int>(credits, (n, g) => n + g.length) != total)
          const Text('기기에 있고 채점 기준이 같은 문항만 집계했습니다.'),
      ],
    );
  }
}
