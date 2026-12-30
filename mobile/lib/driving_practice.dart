part of 'exam_guides.dart';

class DrivingPractice extends StatefulWidget {
  const DrivingPractice({super.key});

  @override
  State<DrivingPractice> createState() => _DrivingPracticeState();
}

class _DrivingPracticeState extends State<DrivingPractice> {
  late final bank = rootBundle
      .loadString('content/driving-extra.json')
      .then((data) => (jsonDecode(data) as List).cast<ExamGuideData>());
  String kind = '동영상형';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('운전면허 유형별 추가 연습')),
    body: FutureBuilder<List<ExamGuideData>>(
      future: bank,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('문제를 불러올 수 없습니다.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final questions = snapshot.data!
            .where((q) => q['kind'] == kind)
            .toList();
        return ListView.builder(
          key: ValueKey(kind),
          padding: const EdgeInsets.all(16),
          itemCount: questions.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '한국도로교통공단 · 2026. 11. 30. 시행\n추가 연습 결과는 성적과 학습 기록에 저장되지 않습니다.',
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final type in [
                        '동영상형',
                        '문장형',
                        '사진형',
                        '일러스트형',
                        '안전표지형',
                      ])
                        ChoiceChip(
                          label: Text(type),
                          selected: kind == type,
                          onSelected: (_) => setState(() => kind = type),
                        ),
                    ],
                  ),
                  Text('${questions.length}문항'),
                ],
              );
            }
            final q = questions[index - 1];
            return ListTile(
              leading: Text("${q['number']}번"),
              title: Text(
                q['prompt'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      DrivingQuestion(items: questions, start: index - 1),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class DrivingQuestion extends StatefulWidget {
  const DrivingQuestion({super.key, required this.items, required this.start});
  final List<ExamGuideData> items;
  final int start;

  @override
  State<DrivingQuestion> createState() => _DrivingQuestionState();
}

class _DrivingQuestionState extends State<DrivingQuestion> {
  late int index = widget.start;
  final selected = <int>{};
  bool submitted = false;

  @override
  Widget build(BuildContext context) {
    final q = widget.items[index];
    final answers = (q['answers'] as List).cast<int>();
    final options = (q['options'] as List).cast<String>();
    final correct =
        selected.length == answers.length && selected.containsAll(answers);
    final compareKey = q['reviewUrl'] != null;
    final points = q['points'] as int?;
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: Text("${q['kind']} · ${q['number']}번")),
      body: ListView(
        key: ValueKey(index),
        padding: const EdgeInsets.all(20),
        children: [
          Text("한국도로교통공단 · 2026. 11. 30. · PDF ${q['page']}쪽"),
          if (q['scene'] != null) ...[
            const SizedBox(height: 12),
            Text('영상 상황 설명', style: title),
            const Text('공식 영상을 글로 옮긴 학습용 문항입니다.'),
            const SizedBox(height: 8),
            Text(q['scene'], style: const TextStyle(height: 1.6)),
            _SourceLink('공식 원본 동영상 보기', q['url']),
          ] else if (q['kind'] != '문장형') ...[
            Text("공식 PDF ${q['page']}쪽에서 ${q['number']}번 자료를 함께 보세요."),
            _SourceLink(
              '공식 PDF 열기',
              'https://www.koroad.or.kr/file/FileDown.do?atchFileId=FID00143753&fileSn=0#page=${q['page']}',
            ),
          ],
          for (final line in q['context']) Text('• $line'),
          if (compareKey) const Text('공단 답과 대조하는 연습입니다. 제출 후 검토 의견도 확인하세요.'),
          const Divider(),
          Text(q['prompt'], style: title),
          Text("${answers.length}개 선택${points == null ? '' : ' · $points점'}"),
          for (var i = 0; i < options.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                selected.contains(i + 1)
                    ? Icons.check_circle
                    : Icons.circle_outlined,
              ),
              selected: selected.contains(i + 1),
              title: Text('${i + 1}. ${options[i]}'),
              onTap: submitted
                  ? null
                  : () => setState(() {
                      if (selected.remove(i + 1)) return;
                      if (answers.length == 1) selected.clear();
                      if (selected.length < answers.length) selected.add(i + 1);
                    }),
            ),
          if (!submitted)
            ElevatedButton(
              onPressed: selected.length != answers.length
                  ? null
                  : () => setState(() => submitted = true),
              child: const Text('정답 제출'),
            )
          else ...[
            Text(
              compareKey
                  ? "공단 답과 ${correct ? '일치' : '불일치'} · 공단 답 ${answers.join(', ')}"
                  : "${correct ? '정답입니다' : '오답입니다'} · 정답 ${answers.join(', ')}",
              style: title,
            ),
            if (points != null) Text('${correct ? points : 0} / $points점'),
            const SizedBox(height: 12),
            if (q['sourceNote'] != null) ...[
              Text(compareKey ? '학습용 검토 의견' : '원문 확인 안내', style: title),
              Text(q['sourceNote']),
              if (compareKey) _SourceLink('검토 근거 보기', q['reviewUrl']),
              const SizedBox(height: 12),
            ],
            Text('공식 해설', style: title),
            Text(
              q['explanation'] == '' ? '원본 해설란이 비어 있습니다.' : q['explanation'],
            ),
            ElevatedButton(
              onPressed: () {
                if (index + 1 == widget.items.length) {
                  Navigator.pop(context);
                  return;
                }
                setState(() {
                  index++;
                  selected.clear();
                  submitted = false;
                });
              },
              child: Text(index + 1 == widget.items.length ? '목록으로' : '다음 문제'),
            ),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
