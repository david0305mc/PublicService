part of 'main.dart';

extension _HannPracticeMenu on _HomeState {
  Future<void> chooseHannPractice(Iterable<Question> candidates) async {
    if (c.busy) return;
    final selection = await showModalBottomSheet<(String, List<Question>)>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          _HannPracticeSheet(controller: c, questions: candidates.toList()),
    );
    if (selection == null || !mounted) return;
    await begin(selection.$2, label: selection.$1, mode: 'quick');
  }
}

class _HannPracticeSheet extends StatefulWidget {
  const _HannPracticeSheet({required this.controller, required this.questions});
  final StudyController controller;
  final List<Question> questions;
  @override
  State<_HannPracticeSheet> createState() => _HannPracticeSheetState();
}

class _HannPracticeSheetState extends State<_HannPracticeSheet> {
  late final levels = {
    for (final q in widget.questions)
      if (isHannProfile(q.data['profileId'])) q.data['profileId'] as String,
  };
  late String level = levels.contains(widget.controller.examTrack?['id'])
      ? widget.controller.examTrack!['id'] as String
      : levels.first;
  final eras = <String>{};
  var filter = HannPracticeFilter.all;
  int amount = 10;

  @override
  Widget build(BuildContext context) {
    final pool = HannPracticePool(
      widget.questions,
      level,
      filter,
      widget.controller,
    );
    final total = pool.count(eras);
    final n = amount > total ? total : amount;
    final name = level == 'hann-basic' ? '기본' : '심화';
    final label =
        '한능검 $name · ${eras.isEmpty ? "전 시대" : eras.join("·")} · ${filter.label}';
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
    void clear() => eras.clear();
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '한능검 $name · 시대별 연습',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (levels.length > 1)
              Wrap(
                spacing: 8,
                children: [
                  for (final id in levels)
                    ChoiceChip(
                      label: Text(id == 'hann-basic' ? '기본' : '심화'),
                      selected: level == id,
                      onSelected: (_) => setState(() {
                        level = id;
                        clear();
                      }),
                    ),
                ],
              ),
            title('풀이 기록'),
            Wrap(
              spacing: 8,
              children: [
                for (final kind in HannPracticeFilter.values)
                  ChoiceChip(
                    label: Text(kind.label),
                    selected: filter == kind,
                    onSelected: (_) => setState(() {
                      filter = kind;
                    }),
                  ),
              ],
            ),
            if (filter == HannPracticeFilter.wrong)
              const Text('마지막으로 풀었을 때 틀렸거나 모의고사에서 비워 둔 문제예요.'),
            title('시대 선택 · 여러 개 선택 가능'),
            const Text('앱에서 문제의 핵심 주제를 기준으로 나눴어요.'),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('전 시대'),
                  selected: eras.isEmpty,
                  onSelected: (_) => setState(clear),
                ),
                for (final era in HannPaper.eras.values)
                  if (pool.groups.containsKey(era) || eras.contains(era))
                    FilterChip(
                      label: Text('$era ${pool.groups[era]?.length ?? 0}'),
                      selected: eras.contains(era),
                      onSelected: (v) => setState(() {
                        if (v) {
                          eras.add(era);
                        } else {
                          eras.remove(era);
                        }
                      }),
                    ),
              ],
            ),
            title('한 번에 풀 문항 수'),
            Wrap(
              spacing: 8,
              children: [
                for (final value in [5, 10, 20])
                  ChoiceChip(
                    label: Text('$value문항'),
                    selected: value == amount,
                    onSelected: (_) => setState(() {
                      amount = value;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              total == 0
                  ? '조건에 맞는 문항이 없습니다. 시대나 풀이 기록을 바꿔 보세요.'
                  : '선택한 시대와 회차를 번갈아 뽑아요. 전원 정답 문항은 제외합니다.',
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.shuffle),
              onPressed: total == 0
                  ? null
                  : () => Navigator.pop(context, (label, pool.draw(eras, n))),
              label: Text('$total문항 중 $n문항 풀기'),
            ),
          ],
        ),
      ),
    );
  }
}
