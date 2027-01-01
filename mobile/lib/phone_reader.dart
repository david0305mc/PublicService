part of 'main.dart';

class _ReaderSizeButton extends StatelessWidget {
  const _ReaderSizeButton(this.controller);
  final StudyController controller;
  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: '글자 크기',
    icon: const Icon(Icons.format_size),
    initialValue: controller.readerSize,
    onSelected: (size) async {
      try {
        await controller.setReaderSize(size);
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('글자 크기를 저장하지 못했습니다.')));
        }
      }
    },
    itemBuilder: (_) => [
      for (final entry in {
        15: '작게',
        17: '기본',
        19: '크게',
        21: '더 크게',
        23: '아주 크게',
      }.entries)
        CheckedPopupMenuItem(
          value: entry.key,
          checked: controller.readerSize == entry.key,
          child: Text(
            entry.value,
            style: TextStyle(fontSize: entry.key.toDouble()),
          ),
        ),
    ],
  );
}

class _Numbers extends StatelessWidget {
  const _Numbers({
    required this.count,
    required this.selected,
    required this.onSelect,
  });
  final int count;
  final int? selected;
  final ValueChanged<int>? onSelect;
  @override
  Widget build(BuildContext context) => Row(
    spacing: 6,
    children: [
      for (int i = 0; i < count; i++)
        Expanded(
          child: Semantics(
            selected: i == selected,
            child: OutlinedButton(
              key: ValueKey('practice-option-$i'),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 46),
                backgroundColor: selected == i ? pine : Colors.white,
                foregroundColor: selected == i ? Colors.white : pine,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onSelect == null ? null : () => onSelect!(i),
              child: Text(
                '${i + 1}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

// Pass the current question's selection callback across the fullscreen route.
class _ZoomPicker extends InheritedWidget {
  const _ZoomPicker({required this.choices, required super.child});
  final _AnswerChoices choices;
  static _ZoomPicker? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ZoomPicker>();
  @override
  bool updateShouldNotify(_ZoomPicker oldWidget) =>
      oldWidget.choices != choices;
  Widget bar() {
    var selected = choices.selected;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: StatefulBuilder(
          builder: (context, update) => _Numbers(
            count: choices.question.options.length,
            selected: selected,
            onSelect: (i) {
              choices.onSelect?.call(i);
              update(() => selected = i);
            },
          ),
        ),
      ),
    );
  }
}

class _PhoneActions extends StatelessWidget {
  const _PhoneActions({
    required this.done,
    required this.button,
    required this.numbers,
    required this.confidence,
    required this.change,
  });
  final bool done;
  final Widget button;
  final Widget? numbers;
  final String confidence;
  final ValueChanged<String> change;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size.height * .42),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!done)
                  Flexible(
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        children: [
                          ?numbers,
                          Row(
                            children: [
                              for (final e in {
                                'sure': '확실해요',
                                'unsure': '헷갈려요',
                                'unknown': '모르겠어요',
                              }.entries)
                                Expanded(
                                  child: Semantics(
                                    selected: e.key == confidence,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        foregroundColor: e.key == confidence
                                            ? pine
                                            : Colors.black54,
                                      ),
                                      onPressed: () => change(e.key),
                                      child: Text(
                                        '${e.key == confidence ? "✓ " : ""}${e.value}',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontWeight: e.key == confidence
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                button,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhonePaper extends StatelessWidget {
  const _PhonePaper({
    super.key,
    required this.controller,
    required this.q,
    required this.saved,
    required this.choices,
    required this.sources,
    required this.progress,
    required this.scroll,
  });
  final StudyController controller;
  final Question q;
  final Map? saved;
  final _AnswerChoices choices;
  final List<Widget> sources;
  final double progress;
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) {
    final done = saved != null || q.key.isEmpty || q.autoCredit;
    final answer = choices.selected;
    final correct = saved?['correct'] == true;
    final compact = q.presentation.choices.isEmpty;
    final color = correct ? pine : _wrongInk;
    final stem = Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(compact ? 4 : 12),
        child: _questionStem(q),
      ),
    );
    return SafeArea(
      top: false,
      bottom: false,
      child: Column(
        children: [
          LinearProgressIndicator(value: progress),
          Expanded(
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${q.official ? "공식 기출" : "자체 예제 · 실제 기출이 아닙니다"} · ${q.label}',
                    style: const TextStyle(
                      color: pine,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (!q.canPractice &&
                      controller.statusEnabled(StatusOption.notice))
                    const Text('오답 노트와 학습 통계에서 제외됩니다.'),
                  if (!done)
                    _StatusBadges(
                      controller.visibleStatuses(q, submitted: false),
                    ),
                  if (done) ...[
                    if (q.autoCredit)
                      Text(
                        '전원 정답${q.data['points'] == null ? '' : ' · ${q.data["points"]}점'}\n응답하지 않아도 정답으로 인정됩니다.',
                      )
                    else if (saved == null)
                      const Text('정답 없음 · 채점 제외')
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: correct
                              ? const Color(0xffdff6eb)
                              : const Color(0xffffeeee),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  correct ? Icons.check_circle : Icons.cancel,
                                  color: color,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    correct ? '정답이에요!' : '내 답 · 오답',
                                    style: TextStyle(
                                      fontSize: 19,
                                      color: color,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 18,
                              children: [
                                Text(
                                  '내 답 ${answer! + 1}번',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: color,
                                  ),
                                ),
                                Text(
                                  '${q.official ? '공식 최종정답' : '자체 예제 정답'}: ${q.key.map((i) => "${i + 1}번").join(" 또는 ")}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: pine,
                                  ),
                                ),
                              ],
                            ),
                            if (correct)
                              Text(
                                controller.earnedPoint(saved!)
                                    ? '학습 포인트 +1P'
                                    : '이 문제의 오늘 포인트는 이미 받았어요',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: pine,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                  MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(
                        MediaQuery.textScalerOf(context)
                                .scale(controller.readerSize.toDouble()) /
                            17,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (done) ...[
                          ExpansionTile(
                            title: const Text('문제 다시 보기'),
                            children: [stem, choices],
                          ),
                          Card(
                            margin: const EdgeInsets.only(top: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: _Explanation(
                                q,
                                controller: controller,
                                focus: {?answer, ...q.key}.toList(),
                              ),
                            ),
                          ),
                        ] else ...[
                          _ZoomPicker(choices: choices, child: stem),
                          if (!compact) ...[
                            const SizedBox(height: 12),
                            _ZoomPicker(choices: choices, child: choices),
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (q.official && !q.structured)
                    const Text('표·그림·기호는 아래 공식 원본에서 확인해 주세요.'),
                  ExpansionTile(
                    title: const Text('문항 정보 및 출처'),
                    children: [
                      Text(
                        q.technicalPractice
                            ? '${q.year}년 필기 기준 · 스마트 기출 자체 제작'
                            : '책형 ${q.data['booklet'] ?? "—"} · ${q.hannPaper != null ? controller.bank.subjectName(q.subject) : q.data['unit'] ?? ""}${q.data['points'] != null ? " · ${q.data['points']}점" : ""}',
                      ),
                      ...sources,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.index, this.note, this.right);
  final int index;
  final String note;
  final bool right;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: right ? const Color(0xffebf8f2) : const Color(0xfffff2f1),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${index + 1}번 · ${right ? "정답" : "내가 고른 오답"}',
          style: TextStyle(
            color: right ? pine : _wrongInk,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(note, style: const TextStyle(height: 1.6)),
      ],
    ),
  );
}
