part of 'exam_guides.dart';

Future<List<ExamGuideData>> loadPaperCatalog([
  List<ExamGuideData>? loaded,
]) async {
  final guides = (loaded ?? await loadExamGuides())
      .where((g) => paperIds.contains(g['guideId']))
      .toList();
  final past = jsonDecode(
    await rootBundle.loadString('content/past-sheets.json'),
  ) as List;
  final seven = jsonDecode(
    await rootBundle.loadString('content/seven-sheets.json'),
  ) as List;
  for (final sheet in seven) {
    sheet['sevenKey'] = (sheet['paperSha256'] as String).substring(0, 16);
  }
  past.addAll(seven);
  past.addAll(
    jsonDecode(await rootBundle.loadString('content/fire-sheets.json')) as List,
  );
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final notes = <(String, String), ExamGuideData>{};
  for (final path in manifest.listAssets()) {
    if (!path.startsWith('content/paper-notes/') || !path.endsWith('.json')) {
      continue;
    }
    final doc = jsonDecode(await rootBundle.loadString(path)) as ExamGuideData;
    notes[(doc['paperUrl'] as String, doc['subject'] as String)] = doc;
  }
  for (final sheet in past) {
    for (final entry in (sheet['subjects'] as ExamGuideData).entries) {
      final answers = entry.value as String;
      final points = sheet['points'] as String?;
      // Questions marked '+' accept any of the listed answers.
      final accepted = sheet['multiple']?[entry.key] as Map?;
      final commentary = notes[(sheet['paperUrl'] as String, entry.key)];
      final readingPages = commentary?['pageSource'] == 'readingCopy';
      final pageLabel = readingPages ? '열람본' : '문제지';
      // Round 55 and the nine-subject police papers are located by number.
      String place(ExamGuideData note) => note['page'] == null
          ? "$pageLabel ${note['number']}번"
          : "$pageLabel ${note['page']}쪽";
      final solutions = <int, ExamGuideData>{
        for (final q in (commentary?['items'] as List? ?? const []))
          q['number'] as int: q as ExamGuideData,
      };
      final held = <int, String>{
        if (sheet['sevenKey'] != null)
          for (final q in commentary?['pending'] ?? const [])
            q['number'] as int: q['reason'] as String,
      };
      final count = solutions.length;
      guides.add({
        if (readingPages) 'readingCopyUrl': commentary!['readingCopyUrl'],
        'hasSolutions': solutions.isNotEmpty,
        'solutionCount': count,
        'sources': commentary?['sources'] ?? const {},
        ...sheet as ExamGuideData,
        'subject': entry.key,
        if (sheet['locations'] != null)
          'location': sheet['locations'][entry.key],
        'autoCredit': answers.contains('*'),
        'pending': [
          for (final (i, a) in answers.split('').indexed)
            if (a == '-') {'number': i + 1},
        ],
        'items': [
          for (final (i, a) in answers.split('').indexed)
            if (a != '-')
              <String, dynamic>{
                'number': i + 1,
                'answer': switch (a) {
                  '*' => '*',
                  '+' => (accepted!['${i + 1}'] as List).cast<int>(),
                  _ => int.parse(a),
                },
                'reason': ?held[i + 1],
                if (solutions[i + 1] case final note?) ...{
                  'topic': note['topic'],
                  'summary': points == null
                      ? "${place(note)} · 시험 당시 기준\n${note['summary']}"
                      : "${place(note)} · ${points[i]}점\n${note['summary']}",
                  'sources': note['sources'] ?? const <String>[],
                  if (note['notes'] != null) 'notes': note['notes'],
                },
                if (points != null) 'points': int.parse(points[i]),
              },
        ],
      });
    }
  }
  await _includeHistoryEras(guides);
  return guides;
}

class PaperCatalog extends StatefulWidget {
  final StudyController? controller;
  const PaperCatalog({
    this.controller,
    super.key,
    required this.papers,
    this.agency = '경찰청',
    this.subject = '심화',
  });
  final Future<List<ExamGuideData>> papers;
  final String agency;

  /// Which history paper is listed first.
  final String subject;
  @override
  State<PaperCatalog> createState() => _PaperCatalogState();
}

class _PaperCatalogState extends State<PaperCatalog> {
  int _restored(ExamGuideData g) =>
      (g['pending'] as List).where((q) => q['officialAnswer'] != null).length;
  String _coverage(ExamGuideData guide) {
    if (guide['guideId'] != null) {
      return _restored(guide) == 0
          ? '채점 및 해설'
          : '채점 및 해설 ${guide["items"].length}문항';
    }
    final count = guide['solutionCount'] as int;
    if (guide['sevenKey'] != null) {
      final mode = guide['agency'] == '서울특별시' ? 'PDF 연결 후 풀기' : '바로 풀기';
      return count == 0 ? '$mode · 채점' : '$mode · 해설 $count문항';
    }
    if (count == 0) return '채점 전용';
    if (count == (guide['items'] as List).length) return '채점 및 해설';
    return '채점 및 해설 $count문항';
  }

  late String agency = widget.agency;
  late String level = widget.subject;
  late String year = const {'국가직 7급', '지방직 7급', '7급 PSAT'}.contains(agency)
      ? '2025'
      : '2026';
  final subjectSearch = TextEditingController();

  @override
  void dispose() {
    subjectSearch.dispose();
    super.dispose();
  }

  bool get history => agency == '국사편찬위원회';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('공식 문제지 답안지')),
    body: SafeArea(
      child: FutureBuilder<List<ExamGuideData>>(
        future: widget.papers,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('답안지를 불러올 수 없습니다.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.data!.where((g) => g['agency'] == agency);
          final years = all
              .map((g) => (g['examDate'] as String).substring(0, 4))
              .toSet();
          // History learners look for a round, so every year is listed at once.
          final papers = history
              ? (all.where((g) => g['subject'].endsWith(level)).toList()..sort(
                  (a, b) => b['examDate'].compareTo(a['examDate'] as String),
                ))
              : all.where((g) => g['examDate'].startsWith(year));
          final searchable = const {
            '서울특별시',
            '국가직 7급',
            '지방직 7급',
          }.contains(agency);
          final query = subjectSearch.text.replaceAll(RegExp(r'\s+'), '');
          final shown = searchable
              ? (papers
                    .where(
                      (g) => (g['subject'] as String)
                          .replaceAll(RegExp(r'\s+'), '')
                          .contains(query),
                    )
                    .toList()
                  ..sort(
                    (a, b) => (a['subject'] as String).compareTo(
                      b['subject'] as String,
                    ),
                  ))
              : papers;
          return ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                '공식 사이트에서 문제지를 열어 두고 답을 입력하세요. 채점 결과는 학습 기록에 저장되지 않습니다.',
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final a in const {
                    '경찰청': '경찰',
                    '소방청': '소방',
                    '국사편찬위원회': '한능검',
                    '우정사업본부': '계리직',
                    '기상청': '기상직',
                    '인사혁신처': '고졸 경채',
                    '국가직 7급': '국가직 7급',
                    '7급 PSAT': '7급 PSAT',
                    '지방직 7급': '지방직 7급',
                    '서울특별시': '서울시 7급',
                  }.entries)
                    ChoiceChip(
                      label: Text(a.value),
                      selected: agency == a.key,
                      onSelected: (_) => setState(() {
                        if (agency != a.key) subjectSearch.clear();
                        agency = a.key;
                        final own = snapshot.data!
                            .where((g) => g['agency'] == agency)
                            .map(
                              (g) => (g['examDate'] as String).substring(0, 4),
                            )
                            .toSet();
                        // Some agencies only have sheets for the latest year.
                        if (!history && !own.contains(year)) year = own.first;
                      }),
                    ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: [
                  if (history)
                    for (final l in ['심화', '기본'])
                      ChoiceChip(
                        label: Text(l),
                        selected: l == level,
                        onSelected: (_) => setState(() => level = l),
                      )
                  else
                    for (final y in years)
                      ChoiceChip(
                        label: Text(y),
                        selected: y == year,
                        onSelected: (_) => setState(() => year = y),
                      ),
                ],
              ),
              if (agency == '경찰청' || agency == '소방청')
                OutlinedButton.icon(
                  icon: const Icon(Icons.quiz_outlined),
                  label: const Text('PDF로 풀기 · 모의고사'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => UniformPractice(
                        controller: widget.controller,
                        fire: agency == '소방청',
                      ),
                    ),
                  ),
                ),
              if (agency == '경찰청' && year == '2026')
                const Text('1차는 최종정답 확인 중입니다.'),
              if (agency == '경찰청' && year == '2022')
                const Text('2차 경찰학 31번은 공식 답안에 정답 없음으로 표시돼 채점에서 제외합니다.'),
              if (history && level == '심화')
                const Text('80·81회 심화는 기출문제에서 바로 풀 수 있습니다.'),
              if (agency == '국가직 7급' && year == '2025')
                const Text('행정법과 행정학은 기출문제에서 바로 풀 수 있습니다.'),
              if (searchable) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: subjectSearch,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: '과목명 검색',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: subjectSearch.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '검색어 지우기',
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(subjectSearch.clear),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    shown.isEmpty
                        ? '일치하는 과목이 없습니다. 과목명의 일부를 입력해 보세요.'
                        : query.isEmpty
                        ? '전체 ${shown.length}과목'
                        : '전체 ${papers.length}과목 중 ${shown.length}과목',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
              for (final guide in shown)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(guide['exam']),
                        Text(
                          "${guide['subject']} · ${guide['items'].length + _restored(guide)}문항",
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text("${guide['examDate']} 시행 · ${_coverage(guide)}"),
                        if (guide['guideId'] != null)
                          _SourceLink('공식 문제지', guide['links'][0]['url'])
                        else
                          _SourceLink('공식 문제지', guide['paperUrl']),
                        PaperButtons(guide: guide),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
