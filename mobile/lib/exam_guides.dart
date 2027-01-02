import 'dart:async';
import 'dart:math';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'hann_papers.dart';
import 'study.dart' show hannGrade, StudyController;

part 'driving_practice.dart';
part 'paper_sheet.dart';
part 'seven_practice.dart';
part 'paper_catalog.dart';
part 'uniform_practice.dart';

typedef ExamGuideData = Map<String, dynamic>;

String guideAnswerLabel(Object answer) {
  if (answer is List) {
    if (answer.length == 4) return '공식 정답 1~4번 모두 인정';
    return '공식 정답 ${answer.map((n) => "$n번").join(" 또는 ")}';
  }
  return '공식 정답 $answer번';
}

Future<List<ExamGuideData>> loadExamGuides() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final paths =
      manifest
          .listAssets()
          .where(
            (p) => p.startsWith('content/guidebooks/') && p.endsWith('.json'),
          )
          .toList()
        ..sort();
  final guides = await Future.wait(
    paths.map(
      (p) async => jsonDecode(await rootBundle.loadString(p)) as ExamGuideData,
    ),
  );
  final byId = {
    for (var i = 0; i < paths.length; i++)
      paths[i].split('/').last.replaceFirst('.json', ''): guides[i],
  };
  for (final entry in byId.entries) {
    entry.value['guideId'] = entry.key;
  }
  for (final guide in guides) {
    final shared = guide['shared'] as ExamGuideData?;
    if (shared == null) continue;
    final source = byId[shared['guide']]!;
    final originals = {
      for (final item in source['items']) item['number']: item,
    };
    final items = guide['items'] as List;
    final numbers = shared['numbers'] as List;
    for (var i = 0; i < numbers.length; i++) {
      if (numbers[i] == null) continue;
      final item = originals[numbers[i]] as ExamGuideData;
      final references = <String>[];
      for (final key in item['sources']) {
        final id = "${shared['guide']}/$key";
        guide['sources'][id] = source['sources'][key];
        references.add(id);
      }
      items.add({...item, 'number': i + 1, 'sources': references});
    }
    items.sort((a, b) => (a['number'] as int).compareTo(b['number']));
  }
  await _includeHistoryEras(guides);
  return guides;
}

class ExamGuides extends StatefulWidget {
  final StudyController? controller;
  const ExamGuides({super.key, this.controller, this.loader = loadExamGuides});
  final Future<List<ExamGuideData>> Function() loader;

  @override
  State<ExamGuides> createState() => _ExamGuidesState();
}

class _ExamGuidesState extends State<ExamGuides> {
  late final guides = widget.loader();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('기출 해설집')),
    body: SafeArea(
      child: FutureBuilder<List<ExamGuideData>>(
        future: guides,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('해설집을 열 수 없습니다.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              const Text(
                '7급 기출은 바로 풀거나 공식 문제지로 답안지를 작성할 수 있어요. 서울시 7급 자체 출제 문항은 원본 PDF를 연결해 주세요. 결과는 학습 기록에 저장되지 않습니다.',
                style: TextStyle(height: 1.6),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.edit_note),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PaperCatalog(
                      controller: widget.controller,
                      papers: loadPaperCatalog(snapshot.data!),
                    ),
                  ),
                ),
                label: const Text('공식 문제지 답안지'),
              ),
              for (final guide in snapshot.data!)
                Card(
                  child: ListTile(
                    title: Text(guide['subject']),
                    subtitle: Text(
                      "${guide['exam']} · 해설 ${guide['items'].length}개",
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => _GuidePage(guide: guide),
                      ),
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

Widget historyReference(ExamGuideData reference) =>
    _SourceLink(reference['label'] as String, reference['url'] as String);

class _SourceLink extends StatelessWidget {
  const _SourceLink(this.label, this.url);
  final String label;
  final String url;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.open_in_new, size: 17),
    label: Text(label),
    onPressed: () async {
      try {
        if (await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        )) {
          return;
        }
      } catch (_) {
        // The official URL remains selectable if no browser handles it.
      }
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('링크를 열 수 없습니다'),
          content: SelectableText(url),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('닫기'),
            ),
          ],
        ),
      );
    },
  );
}

class _GuidePage extends StatelessWidget {
  const _GuidePage({required this.guide});
  final ExamGuideData guide;

  @override
  Widget build(BuildContext context) {
    final items = guide['items'] as List;
    final publicNumbers = guide['publicNumbers'] as List?;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(guide['subject'])),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 40),
          itemCount: items.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(guide['exam'], style: theme.textTheme.titleMedium),
                    Text("${guide['agency']} · ${guide['examDate']} 시행"),
                    Text("최종정답 공개 ${guide['answerPublished']}"),
                    const SizedBox(height: 8),
                    Text(
                      guide['instructions'],
                      style: const TextStyle(height: 1.5),
                    ),
                    Wrap(
                      children: [
                        for (final link in guide['links'])
                          _SourceLink(link['label'], link['url']),
                      ],
                    ),
                    if (paperIds.contains(guide['guideId']))
                      PaperButtons(guide: guide),
                    const Text('공:부 자체 해설 · 시험일 기준 · 전문 감수 전'),
                    for (final hold in guide['pending'])
                      ExpansionTile(
                        key: PageStorageKey<String>(
                          "pending-${hold['number']}",
                        ),
                        tilePadding: EdgeInsets.zero,
                        title: Text("${hold['number']}번 · 해설 검토 중"),
                        subtitle: const Text('공식 정답과 보류 사유'),
                        expandedAlignment: Alignment.centerLeft,
                        childrenPadding: const EdgeInsets.only(bottom: 12),
                        children: [
                          Text(
                            hold['reason'],
                            style: const TextStyle(height: 1.5),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            }
            final q = items[index - 1];
            final publicIndex = publicNumbers?.indexOf(q['number']) ?? -1;
            final notes = q['notes'] as List;
            return Card(
              child: ExpansionTile(
                key: PageStorageKey<int>(q['number']),
                title: Text(
                  "${publicNumbers == null ? '' : '경채 '}${q['number']}번  ${q['topic']}",
                ),
                subtitle: publicIndex < 0
                    ? null
                    : Text('공채 ${publicIndex + 1}번'),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(
                    guideAnswerLabel(q['answer']),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(q['summary'], style: const TextStyle(height: 1.6)),
                  const Divider(height: 24),
                  for (var i = 0; i < notes.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        "${'①②③④⑤'[i]}  ${notes[i]}",
                        style: const TextStyle(height: 1.5),
                      ),
                    ),
                  for (final id in q['sources'])
                    _SourceLink(
                      guide['sources'][id]['label'],
                      guide['sources'][id]['url'],
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// Match both the level and administration. Some dates have two tests.
Future<void> _includeHistoryEras(Iterable<ExamGuideData> guides) async {
  final history = guides.where(
    (g) => g['agency'] == '국사편찬위원회' && g['hannEras'] == null,
  );
  if (history.isEmpty) return;
  final catalog = await HannPaper.catalog();
  for (final guide in history) {
    final round = RegExp(r'제(\d+)회').firstMatch(guide['exam'] as String)?[1];
    final paper = catalog
        .where(
          (p) =>
              p.round.toString() == round &&
              p.meta['examDate'] == guide['examDate'] &&
              (guide['subject'] as String).endsWith(p.level),
        )
        .firstOrNull;
    if (paper != null) guide['hannEras'] = paper.meta['eras'];
  }
}
