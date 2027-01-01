import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'exam_guides.dart';
import 'hann_papers.dart';
import 'study.dart';

final _spaces = RegExp(r'[\s·.,ㆍ「」『』()]+');
String _compact(String s) => s.toLowerCase().replaceAll(_spaces, '');

/// Answer notes are available without opening or downloading a question paper.
/// Index the commentary only. The original text and printed images stay out.
class HannNote {
  HannNote(
    this.level,
    this.round,
    this.number,
    this.era,
    this.points,
    this.answer,
    this.topic,
    this.summary,
    this.notes,
    this.references,
  );
  final String level, era, answer, topic, summary;
  final int round, number, points;
  final List<String> notes;
  final List<Map<String, dynamic>> references;
  String get title => '제$round회 $level · $number번';
  late final String text = _compact(
    '$title $era $topic $summary ${notes.join(" ")}',
  );

  static Future<List<HannNote>> load(QuestionBank bank) async {
    final rows = <HannNote>[];
    final bundled = bank.questions
        .where(
          (q) =>
              q.official &&
              isHannProfile(q.data['profileId']) &&
              q.hannPaper == null,
        )
        .toList();
    bank.hold(bundled);
    try {
      await bank.ensureLoaded(bundled);
      for (final q in bundled) {
        final round = int.parse(q.id.split('-')[1]);
        rows.add(
          HannNote(
            q.data['profileId'] == 'hann-basic' ? '기본' : '심화',
            round,
            q.data['number'] as int,
            q.data['unit'] as String,
            q.data['points'] as int,
            q.key.map((key) => '${key + 1}번').join(' 또는 '),
            q.topic ?? '',
            q.explanation,
            q.choiceNotes.cast<String>(),
            q.hannReferences,
          ),
        );
      }
    } finally {
      bank.release(bundled);
    }
    for (final p in await HannPaper.catalog()) {
      final raw = await rootBundle.loadString(
        'content/${p.meta['commentary']}',
      );
      final doc = jsonDecode(raw) as Map;
      for (final item in doc['items'] as List) {
        final n = item['number'] as int;
        final key = p.meta['answers'][n - 1];
        rows.add(
          HannNote(
            p.level,
            p.round,
            n,
            HannPaper.eras[p.meta['eras'][n - 1]]!,
            int.parse(p.meta['points'][n - 1]),
            key == '*' ? '전원 정답' : '$key번',
            item['topic'],
            (item['summary'] as String).replaceFirst(
              RegExp(r'^문제지 \d+쪽 · [123]점\n'),
              '',
            ),
            (item['notes'] as List).cast<String>(),
            [for (final id in item['sources'] ?? const []) doc['sources'][id]],
          ),
        );
      }
    }
    rows.sort((a, b) {
      if (a.round != b.round) return b.round.compareTo(a.round);
      if (a.level != b.level) return a.level == '심화' ? -1 : 1;
      return a.number.compareTo(b.number);
    });
    return rows;
  }
}

class HannNotes extends StatefulWidget {
  const HannNotes({super.key, required this.bank, this.paper});
  final QuestionBank bank;
  final HannPaper? paper;
  @override
  State<HannNotes> createState() => _HannNotesState();
}

class _HannNotesState extends State<HannNotes> {
  late Future<List<HannNote>> future = HannNote.load(widget.bank);
  final search = TextEditingController();
  late String? level = widget.paper?.level;
  late int? round = widget.paper?.round;
  String? era;
  String query = '';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget dropdown<T extends Object>(
    String name,
    T? current,
    Iterable<T> options,
    String Function(T) label,
    void Function(T?) changed,
  ) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: DropdownButton<T>(
        value: current,
        hint: Text(name),
        items: [
          DropdownMenuItem<T>(child: Text(name)),
          for (final option in options)
            DropdownMenuItem<T>(value: option, child: Text(label(option))),
        ],
        onChanged: (v) => setState(() => changed(v)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('한능검 해설 검색')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '예) 주자감, 독립 협회, 43번',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: '검색어 지우기',
                        onPressed: () {
                          search.clear();
                          setState(() => query = '');
                        },
                      ),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<HannNote>>(
              future: future,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: () =>
                          setState(() => future = HannNote.load(widget.bank)),
                      child: const Text('해설 다시 불러오기'),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snapshot.requireData;
                final scope = rows.where(
                  (r) => level == null || r.level == level,
                );
                final numbers = scope.map((r) => r.round).toSet();
                final normalized = _compact(query);
                final numberQuery = RegExp(
                  r'^(?:제?(\d{1,2})회)?(심화|기본)?(\d{1,2})번$',
                ).firstMatch(normalized);
                bool matches(HannNote r) {
                  if (numberQuery == null) {
                    return normalized.isEmpty || r.text.contains(normalized);
                  }
                  return (numberQuery[1] == null ||
                          int.parse(numberQuery[1]!) == r.round) &&
                      (numberQuery[2] == null || numberQuery[2] == r.level) &&
                      int.parse(numberQuery[3]!) == r.number;
                }

                final visible = scope
                    .where(
                      (r) =>
                          (round == null || r.round == round) &&
                          (era == null || r.era == era) &&
                          matches(r),
                    )
                    .toList();
                return CustomScrollView(
                  key: ValueKey((level, round, era, query)),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '문제지 없이도 정답과 자체 해설을 볼 수 있어요. 전문 감수 전 학습 자료입니다.',
                            ),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  dropdown<String>(
                                    '전체 급수',
                                    level,
                                    ['심화', '기본'],
                                    (v) => v,
                                    (v) {
                                      level = v;
                                      round = null;
                                    },
                                  ),
                                  dropdown<int>(
                                    '전체 회차',
                                    round,
                                    numbers,
                                    (v) => '제$v회',
                                    (v) => round = v,
                                  ),
                                  dropdown<String>(
                                    '전 시대',
                                    era,
                                    HannPaper.eras.values,
                                    (v) => v,
                                    (v) => era = v,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '해설 ${visible.length}문항',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (visible.isEmpty)
                              const Text('일치하는 해설이 없어요. 검색어나 범위를 바꿔 보세요.'),
                          ],
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, i) {
                        final row = visible[i];
                        final match = row.notes.indexWhere(
                          (s) =>
                              normalized.isNotEmpty &&
                              _compact(s).contains(normalized),
                        );
                        return ExpansionTile(
                          key: PageStorageKey(row.title),
                          title: Text(row.title),
                          subtitle: Text(
                            '${row.era} · ${row.points}점 · ${row.topic.isNotEmpty ? row.topic : row.summary}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          expandedCrossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            16,
                          ),
                          children: [
                            Text(
                              '정답 · ${row.answer}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              row.summary,
                              style: const TextStyle(height: 1.55),
                            ),
                            const Divider(),
                            for (final j in row.notes.asMap().keys)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  '${'①②③④⑤'[j]}  ${row.notes[j]}',
                                  style: TextStyle(
                                    height: 1.55,
                                    fontWeight: match == j
                                        ? FontWeight.bold
                                        : null,
                                  ),
                                ),
                              ),
                            for (final ref in row.references)
                              historyReference(ref),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
