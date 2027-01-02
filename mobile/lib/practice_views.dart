part of 'main.dart';

class _Explanation extends StatelessWidget {
  const _Explanation(this.q, {this.focus, this.controller});
  final StudyController? controller;
  final List<int>? focus;
  final Question q;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (focus != null)
        const Text(
          '핵심 해설',
          style: TextStyle(
            color: pine,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      _StatusBadges(
        controller?.visibleStatuses(q, submitted: true) ?? q.statuses,
      ),
      if (!q.pendingExplanation && q.key.isNotEmpty)
        const Text(
          '스마트 기출 자체 해설',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      const SizedBox(height: 8),
      if (q.topic != null)
        Text(
          "${q.data['unit']} · ${q.topic}",
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      if (!q.pendingExplanation ||
          (controller?.statusEnabled(StatusOption.pending) ?? true))
        Text(q.explanation, style: const TextStyle(fontSize: 16, height: 1.7)),
      if (q.solutionHtml.isNotEmpty) PaperHtml(q.solutionHtml),
      if (focus != null && q.choiceNotes.isNotEmpty) ...[
        for (final i in focus!)
          if (i < q.choiceNotes.length)
            _Note(i, q.choiceNotes[i], q.key.contains(i)),
        if (q.choiceNotes.asMap().keys.any((i) => !focus!.contains(i)))
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(focus!.isEmpty ? '선택지별 해설' : '나머지 선택지 해설'),
            children: [
              for (final e in q.choiceNotes.asMap().entries)
                if (!focus!.contains(e.key))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${e.key + 1}번 · ${e.value}',
                      style: const TextStyle(height: 1.55),
                    ),
                  ),
            ],
          ),
      ] else
        for (final entry in q.choiceNotes.asMap().entries)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${entry.key + 1}번 · ${entry.value}',
              style: const TextStyle(height: 1.6),
            ),
          ),
      for (final source in q.hannReferences) historyReference(source),
      if (q.review case final Map review) ...[
        const Divider(),
        Text(
          '법령 검토 기준일 ${review["checked"] ?? "미기재"}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(
          '출제 당시 정답 ${q.key.map((i) => i + 1).join(" 또는 ")}번 · 검토일 기준 ${review["answer"] is int ? "${review["answer"] + 1}번" : "정답 미확정"}',
        ),
        Text(review['basis'] as String? ?? ''),
        if (review['url'] case final String url)
          TextButton(
            onPressed: () async {
              try {
                await openSource(url);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('법령 근거를 열지 못했습니다.')),
                  );
                }
              }
            },
            child: const Text('법령 근거 보기'),
          ),
      ] else if (q.review != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '법령 검토 메모: ${q.review}\n이 학습은 출제 당시 공식 정답 기준입니다.',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      const SizedBox(height: 12),
      const Text(
        '자체 해설은 공식 해설이 아니며 전문 감수 완료를 뜻하지 않습니다.',
        style: TextStyle(fontSize: 12, color: Colors.black54),
      ),
    ],
  );
}

const _wrongInk = Color(0xFFA13032);

class _AnswerChoices extends StatelessWidget {
  const _AnswerChoices({
    required this.question,
    required this.selected,
    this.correct,
    this.onSelect,
    this.keyPrefix = 'practice-option',
  });
  final Question question;
  final int? selected;
  final List<int>? correct;
  final ValueChanged<int>? onSelect;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final choices = question.presentation.choices;
    final compact = choices.isEmpty;
    final tiles = question.hannLayout?.hasTiles ?? false;
    Widget option(int i) {
      final picked = selected == i;
      final right = correct?.contains(i) ?? false;
      final wrong = picked && correct != null && !right;
      final ink = wrong ? _wrongInk : pine;
      final status = right
          ? (picked ? '내 답 · 정답' : '정답')
          : wrong
          ? '내 답 · 오답'
          : null;
      return Semantics(
        selected: picked,
        label: compact ? '${i + 1}번 ${status ?? ''}' : null,
        child: OutlinedButton(
          key: ValueKey('$keyPrefix-$i'),
          onPressed: onSelect == null ? null : () => onSelect!(i),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(50, 50),
            foregroundColor: Colors.black87,
            disabledForegroundColor: Colors.black87,
            padding: EdgeInsets.all(
              tiles
                  ? 6
                  : compact
                  ? 10
                  : 14,
            ),
            backgroundColor: wrong
                ? const Color(0xFFFFEEEE)
                : right || picked
                ? const Color(0xFFE1F6EC)
                : Colors.white,
            side: BorderSide(
              color: right || picked ? ink : const Color(0xFF899E97),
              width: picked ? 2 : 1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: tiles
              ? Column(
                  children: [
                    if (status != null)
                      Text(
                        status,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    _HannPrint(
                      question,
                      i + 1,
                      key: ValueKey('${question.id}:option:$i'),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      constraints: BoxConstraints(
                        minWidth: compact ? 24 : 30,
                        minHeight: compact ? 24 : 30,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: right || picked ? ink : const Color(0xFFEAF2EF),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: right || picked ? Colors.white : pine,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (status != null)
                              Text(
                                status,
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            if (question.hannLayout case final layout?)
                              Text(
                                layout.words[i + 1],
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 16,
                                  height: 1.5,
                                ),
                                key: ValueKey('${question.id}:option:$i'),
                              )
                            else
                              PaperHtml(choices[i]),
                          ],
                        ),
                      ),
                    ] else if (right || wrong)
                      Icon(
                        right ? Icons.check : Icons.close,
                        size: 18,
                        color: ink,
                      ),
                  ],
                ),
        ),
      );
    }

    if (compact &&
        correct == null &&
        !_isTablet(context) &&
        keyPrefix == 'practice-option') {
      return _Numbers(
        count: question.options.length,
        selected: selected,
        onSelect: onSelect,
      );
    }
    final items = List.generate(question.options.length, option);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: tiles
          ? LayoutBuilder(
              builder: (context, c) {
                final columns = c.maxWidth < 238
                    ? 1
                    : c.maxWidth >= 660
                    ? 3
                    : 2;
                final w = (c.maxWidth - 10 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (i, item) in items.indexed)
                      SizedBox(
                        width: question.hannLayout!.wideTile(i + 1)
                            ? c.maxWidth
                            : w,
                        child: item,
                      ),
                  ],
                );
              },
            )
          : compact
          ? Wrap(spacing: 8, runSpacing: 8, children: items)
          : Column(
              spacing: 10,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: items,
            ),
    );
  }
}

// The active checkpoint is cleared on completion. Keep only this run's
// selections for the lifetime of the result screen, independent of history.
class _PracticeResult {
  _PracticeResult(this.questions, Map session)
    : label = session['label'] as String? ?? '기출 풀이',
      answers = {
        for (final q in questions)
          q.id: session['answers'][q.id]?['answer'] as int?,
      };
  final String label;
  final List<Question> questions;
  final Map<String, int?> answers;
  bool correct(Question q) => q.autoCredit || q.key.contains(answers[q.id]);
  late final history =
      questions.isNotEmpty &&
      questions.every(
        (q) => isHannProfile(q.data['profileId']) && q.data['points'] is int,
      );
  // Partial exercises and cross-round collections have no certification grade.
  late final fullPaper =
      history &&
      graded.length == 50 &&
      questions.length == 50 &&
      questions.map((q) => q.data['examId']).toSet().length == 1 &&
      questions
          .map((q) => q.data['number'])
          .toSet()
          .containsAll(List.generate(50, (i) => i + 1)) &&
      possible == 100;
  late final possible = graded.fold<int>(
    0,
    (sum, q) => sum + (q.data['points'] as int),
  );
  late final earned = graded
      .where(correct)
      .fold<int>(0, (sum, q) => sum + (q.data['points'] as int));
  String get headline {
    if (!history || graded.isEmpty) return graded.isEmpty ? score : '$score점';
    return fullPaper ? '$earned점' : '$earned / $possible점';
  }

  Widget eraReport() {
    final groups = <String, List<bool>>{};
    var credits = 0;
    for (final q in graded) {
      if (q.autoCredit) {
        credits++;
        continue;
      }
      final unit = q.data['unit'];
      if (unit is String) (groups[unit] ??= []).add(correct(q));
    }
    return HannEraReport(
      groups: groups,
      credits: credits,
      total: graded.length,
    );
  }

  late final graded = questions
      .where((q) => q.canPractice || (history && q.autoCredit))
      .toList();
  late final wrong = graded
      .where((q) => answers[q.id] != null && !correct(q))
      .toList();
  late final count = graded.where(correct).length;
  int get unanswered => graded.length - count - wrong.length;
  String get score {
    if (graded.isEmpty) return '채점 제외';
    final percent = 100 * count / graded.length;
    return percent.toStringAsFixed(percent == percent.round() ? 0 : 1);
  }

  String status(Question q) => q.autoCredit
      ? '전원 정답'
      : q.key.isEmpty
      ? '채점 제외'
      : answers[q.id] == null
      ? '미응답'
      : correct(q)
      ? '정답'
      : '오답';
}

class _PracticeSummary extends StatelessWidget {
  final StudyController controller;
  const _PracticeSummary({
    required this.controller,
    required this.result,
    required this.retry,
  });
  final _PracticeResult result;
  final VoidCallback? retry;

  void review(BuildContext context, [int? index]) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(index == null ? '전체 해설' : '${index + 1}번 해설'),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: index == null ? result.questions.length : 1,
                  separatorBuilder: (_, _) => const Divider(height: 40),
                  itemBuilder: (_, i) {
                    final n = index ?? i;
                    final q = result.questions[n];
                    final answer = result.answers[q.id];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${n + 1}번 · ${result.status(q)}',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: q.key.isEmpty
                                ? Colors.black54
                                : result.correct(q)
                                ? pine
                                : _wrongInk,
                          ),
                        ),
                        Text(q.label),
                        const SizedBox(height: 8),
                        if (q.autoCredit)
                          Text('공식 정정 · 응답 여부와 관계없이 ${q.data['points']}점')
                        else if (q.key.isNotEmpty)
                          Text(
                            '내 답 ${answer == null ? "미응답" : "${answer + 1}번"} · 정답 ${q.key.map((k) => "${k + 1}번").join(" 또는 ")}',
                          ),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: _questionStem(q),
                          ),
                        ),
                        _AnswerChoices(
                          question: q,
                          selected: answer,
                          correct: q.key,
                        ),
                        _Explanation(q, controller: controller),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final excluded = result.questions.length - result.graded.length;
    return Scaffold(
      appBar: AppBar(title: const Text('학습 결과')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  result.label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: pine,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.all(20),
                  child: DefaultTextStyle(
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result.headline,
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (result.fullPaper)
                          Text(
                            '배점 반영 · ${hannGrade(result.earned, basic: result.questions.first.data["profileId"] == "hann-basic")} (연습 기준)',
                          ),
                        if (result.graded.isNotEmpty)
                          Text(
                            '정답 ${result.count}개 · 오답 ${result.wrong.length}개 · 정답률 ${result.score}%',
                          ),
                        if (result.unanswered > 0)
                          Text('미응답 ${result.unanswered}개'),
                        if (excluded > 0) Text('채점 제외 $excluded개'),
                      ],
                    ),
                  ),
                ),
                if (result.history && result.graded.length > 1)
                  result.eraReport(),
                const SizedBox(height: 20),
                const Text(
                  '문항별 결과',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Text('번호를 누르면 내 답과 해설을 볼 수 있어요.'),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, box) {
                    final minWidth =
                        MediaQuery.textScalerOf(context).scale(16) * 3.6;
                    final columns = ((box.maxWidth + 8) / (minWidth + 8))
                        .floor()
                        .clamp(1, 5);
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (i, q) in result.questions.indexed)
                          SizedBox(
                            width: (box.maxWidth + 8) / columns - 8,
                            child: _ResultNumber(
                              number: i + 1,
                              status: result.status(q),
                              open: () => review(context, i),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                if (result.wrong.isNotEmpty)
                  FilledButton(
                    onPressed: retry,
                    child: const Text('오답만 다시 풀기'),
                  ),
                OutlinedButton(
                  onPressed: () => review(context),
                  child: const Text('전체 해설 보기'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('학습 공간으로'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultNumber extends StatelessWidget {
  const _ResultNumber({
    required this.number,
    required this.status,
    required this.open,
  });
  final int number;
  final String status;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final (icon, color, background) = switch (status) {
      '정답' || '전원 정답' => (Icons.check, pine, const Color(0xFFE1F6EC)),
      '채점 제외' => (Icons.remove, Colors.black54, const Color(0xFFEEEEEE)),
      _ => (Icons.close, _wrongInk, const Color(0xFFFFEEEE)),
    };
    return Semantics(
      label: '$number번 $status',
      button: true,
      onTap: open,
      excludeSemantics: true,
      child: TextButton(
        key: ValueKey('result-$number'),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 8),
          backgroundColor: background,
          foregroundColor: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: open,
        child: Column(
          children: [
            Text(
              '$number',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Icon(icon, size: 18),
          ],
        ),
      ),
    );
  }
}

class _StatusBadges extends StatelessWidget {
  const _StatusBadges(this.flags);
  final List<QuestionStatus> flags;
  @override
  Widget build(BuildContext context) {
    if (flags.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final flag in flags)
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: switch (flag) {
                  QuestionStatus.error ||
                  QuestionStatus.unscored => const Color(0xffffe1e1),
                  QuestionStatus.multiple ||
                  QuestionStatus.pending => const Color(0xffffedc8),
                  QuestionStatus.credit => const Color(0xffd8f3e6),
                  _ => const Color(0xffdeebff),
                },
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 5,
                  horizontal: 10,
                ),
                child: Text(
                  flag.label,
                  style: const TextStyle(
                    color: Color(0xff243447),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
