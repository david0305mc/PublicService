part of 'main.dart';

class _Totals {
  _Totals(Map<String, StudyDay> days, DateTime now) {
    for (final d in days.values) {
      all.total += d.total;
      all.correct += d.correct;
    }
    final end = days.containsKey(dayKey(now)) ? now.day : now.day - 1;
    while (days.containsKey(
      dayKey(DateTime(now.year, now.month, end - streak)),
    )) {
      streak++;
    }
  }
  int streak = 0;
  final all = StudyDay();
}

extension _MyPage on _HomeState {
  void openMistakes({String? subject, bool all = true}) {
    updateView(() {
      revisions
        ..reset(all: all)
        ..select(_ReviewMode.wrong)
        ..subject = subject;
      tab = 3;
    });
    revisions.top();
  }

  Widget settings() {
    final sync = SyncScope.maybeOf(context);
    final google = GoogleAccountScope.maybeOf(context)?.signedIn ?? false;
    final updates = AppUpdateScope.maybeOf(context);
    final days = studyDays(c.state);
    final totals = _Totals(days, DateTime.now());
    final guest = c.account == null && !google && !(sync?.active ?? false);
    Widget metric(
      String title,
      String value,
      IconData icon,
      VoidCallback onTap, {
      Color color = pine,
    }) => Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
          child: Column(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Color(0xFF52665F)),
              ),
            ],
          ),
        ),
      ),
    );
    final accountCards = <Widget>[
      Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (guest) ...[
              const ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(0xffe0efe8),
                  child: Icon(Icons.person_outline, color: pine),
                ),
                title: Text(
                  '게스트로 학습 중',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                subtitle: Text('이 기기에만 저장 중'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  sync?.enabled == true
                      ? '로그인하면 핵심 기록이 자동으로 동기화돼요.'
                      : '앱을 삭제하거나 기기를 잃어버리면 기록을 복구할 수 없어요.',
                  style: const TextStyle(fontSize: 13, height: 1.5),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.all(16),
                child: google || (sync?.active ?? false)
                    ? GoogleAccountCard(controller: c)
                    : const SignedOutAccountCard(),
              ),
            if (!(sync?.active ?? false) && !google)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: OutlinedButton.icon(
                  onPressed: c.busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (routeContext) => LoginScreen(
                              controller: c,
                              onGoogleConnected: () {
                                if (routeContext.mounted) {
                                  Navigator.of(routeContext).pop();
                                }
                              },
                              onGuest: () async {
                                await c.continueAsGuest();
                                if (routeContext.mounted) {
                                  Navigator.of(routeContext).pop();
                                }
                              },
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.login),
                  label: const Text('로그인 방법 보기'),
                ),
              ),
            if (c.state['mobileBeforeMerge'] != null)
              TextButton(
                onPressed: c.busy
                    ? null
                    : () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('합치기 전 기록으로 돌아갈까요?'),
                            content: Text(
                              '합친 뒤 추가한 기록도 바뀝니다.${c.account == null ? '' : ' 로그인한 계정과 다른 기기에도 반영됩니다.'}',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('취소'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('되돌리기'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true) {
                          await perform(c.undoMerge);
                        }
                      },
                child: const Text('합치기 전 기록으로 되돌리기'),
              ),

            const Divider(height: 12, indent: 16, endIndent: 16),
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: pine),
              title: Text(
                c.examTitle,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: const Text(
                '시험 변경 ›',
                style: TextStyle(color: pine, fontWeight: FontWeight.bold),
              ),
              onTap: c.busy ? null : chooseExamV2,
            ),
          ],
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      '학습 요약',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  TextButton(onPressed: showStats, child: const Text('자세히')),
                ],
              ),
              Row(
                children: [
                  metric(
                    '학습 문항',
                    '${c.progress.length}개',
                    Icons.task_alt,
                    showStats,
                  ),
                  metric(
                    '정답률',
                    totals.all.accuracy,
                    Icons.track_changes,
                    showStats,
                  ),
                  metric(
                    '연속 학습',
                    '${totals.streak}일',
                    Icons.local_fire_department_rounded,
                    showStats,
                    color: const Color(0xffda5e22),
                  ),
                ],
              ),
              const Divider(height: 10),
              Row(
                children: [
                  metric(
                    '내 책장',
                    '${c.savedPapers.length}권',
                    Icons.menu_book_outlined,
                    () => updateView(() {
                      shelf.reset();
                      scope = ExamScope.all;
                      tab = 2;
                    }),
                  ),
                  metric(
                    '오답',
                    '${wrong.length}개',
                    Icons.edit_note,
                    () => openMistakes(),
                    color: const Color(0xffbb493c),
                  ),
                  metric(
                    '누적 포인트',
                    '${c.points}P',
                    Icons.stars_rounded,
                    showStats,
                    color: const Color(0xffce870b),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
    final calendar = _Calendar(days);
    final insights = <Widget>[
      calendar,
      Card(
        child: ListTile(
          leading: const Icon(Icons.insights, color: pine),
          title: const Text('과목별 분석'),
          subtitle: const Text('취약 과목부터 오답 복습하기'),
          trailing: const Icon(Icons.chevron_right),
          onTap: showStats,
        ),
      ),
    ];
    final preferences = <Widget>[
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.track_changes),
              title: const Text('하루 목표'),
              trailing: Text(
                "${c.state['settings']['dailyGoal']}문항  ›",
                style: const TextStyle(
                  color: pine,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: chooseGoal,
            ),
            ExpansionTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('문항 상태 표시 및 채점'),
              children: [
                for (final o in StatusOption.values)
                  SwitchListTile(
                    title: Text(o.title),
                    subtitle: Text(o.description),
                    value: c.statusEnabled(o),
                    onChanged: (v) => perform(() => c.setStatusOption(o, v)),
                  ),
              ],
            ),
            const ExpansionTile(
              leading: Icon(Icons.privacy_tip_outlined),
              title: Text('개인정보 및 기록 관리'),
              childrenPadding: EdgeInsets.all(12),
              children: [PrivacyLinks()],
            ),
            ExpansionTile(
              leading: Badge(
                isLabelVisible: updates?.showNotice ?? false,
                child: const Icon(Icons.info_outline),
              ),
              title: const Text('앱 및 자료 안내'),
              subtitle: updates?.showNotice == true
                  ? const Text('새 버전이 있어요')
                  : null,
              childrenPadding: const EdgeInsets.all(16),
              children: [
                if (updates != null) const AppUpdateSettings(),
                const Text(
                  '스마트 기출은 정부 기관의 공식 앱이 아닙니다.\n기출 원문·공식 최종정답과 자체 해설을 구분합니다. 자체 해설은 전문 감수 완료를 뜻하지 않습니다.\n일부 문자 전사 문항은 표·그림 확인에 공식 원본이 필요합니다. 원본 링크는 온라인에서 열립니다.\n한능검 자료의 상업 이용 권한 확인은 미완료입니다.',
                  style: TextStyle(height: 1.7),
                ),
                const SizedBox(height: 12),
                Text(
                  '자료 ${c.bank.version}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
    Widget list(List<Widget> children) => ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: children,
    );
    if (_twoPanes(context) && tab == 4) {
      return _TabletPair(
        left: list([...accountCards, ...preferences]),
        right: stats(calendar: calendar),
      );
    }
    return list([...accountCards, ...insights, ...preferences]);
  }

  Widget stats({Widget? calendar}) {
    final now = DateTime.now();
    var all = !c.hasExam;
    return StatefulBuilder(
      builder: (page, refresh) {
        final subjects = <String, List<Question>>{};
        for (final q in c.bank.questions) {
          if (q.key.isNotEmpty && (all || c.matchesMyExam(q))) {
            (subjects[q.subject] ??= []).add(q);
          }
        }
        final rows =
            subjects.entries.map((e) {
              final done = e.value
                  .where((q) => c.progress.containsKey(q.id))
                  .length;
              final mistakes = e.value
                  .where((q) => c.progress[q.id]?['correct'] == false)
                  .length;
              return (
                id: e.key,
                total: e.value.length,
                done: done,
                mistakes: mistakes,
                accuracy: done == 0 ? 2.0 : 1 - mistakes / done,
              );
            }).toList()..sort(
              (a, b) => a.accuracy.compareTo(b.accuracy) != 0
                  ? a.accuracy.compareTo(b.accuracy)
                  : b.done.compareTo(a.done),
            );
        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: rows.length + 1,
          itemBuilder: (_, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (calendar != null)
                    calendar
                  else
                    panel(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '포인트 이번 주 ${c.pointsInWeek(now)}P · 누적 ${c.points}P',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '오늘 +${c.pointsOn(dayKey(now))}P · 지난주 ${c.pointsLastWeek(now)}P',
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            '정답은 문항당 하루 1P씩 쌓여요. 매주 월요일에 주간 집계가 시작돼요.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  sectionV2('과목별 분석'),
                  if (c.hasExam)
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final v in [false, true])
                          ChoiceChip(
                            label: Text(v ? '전체' : '내 시험'),
                            selected: all == v,
                            onSelected: (_) => refresh(() => all = v),
                          ),
                      ],
                    ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Text('문항별 마지막 채점 기준 · 정답률이 낮은 순'),
                  ),
                  if (rows.isEmpty) const Text('채점 가능한 문항이 없어요.'),
                ],
              );
            }
            final r = rows[index - 1];
            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                title: Text(
                  c.bank.subjectName(r.id),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 5),
                    Text(
                      "진도 ${r.done}/${r.total}  ·  정답률 ${r.done == 0 ? '—' : '${(100 * r.accuracy).round()}%'}",
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: r.done / r.total,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                ),
                trailing: r.mistakes == 0
                    ? null
                    : Text(
                        '오답 ${r.mistakes} ›',
                        style: const TextStyle(
                          color: pine,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                onTap: r.mistakes == 0
                    ? null
                    : () {
                        if (calendar == null) Navigator.pop(page);
                        openMistakes(subject: r.id, all: all);
                      },
              ),
            );
          },
        );
      },
    );
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar(this.days);
  final Map<String, StudyDay> days;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  DateTime selected = DateTime.now();
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final first = DateTime(selected.year, selected.month);
    final offset = first.weekday % 7;
    final count = DateTime(first.year, first.month + 1, 0).day;
    final current = now.year == first.year && now.month == first.month;
    final d = widget.days[dayKey(selected)] ?? StudyDay();
    Widget cell(int day) {
      if (day < 1 || day > count) return const Expanded(child: SizedBox());
      final date = DateTime(first.year, first.month, day);
      final n = widget.days[dayKey(date)]?.total ?? 0;
      final active = selected.day == day;
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          label: '${date.month}월 $day일 $n회 풀이',
          child: InkWell(
            onTap: date.isAfter(now)
                ? null
                : () => setState(() => selected = date),
            child: Container(
              alignment: Alignment.center,
              margin: const EdgeInsets.all(2),
              constraints: const BoxConstraints(minHeight: 36),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: active
                    ? pine
                    : n > 0
                    ? const Color(0xffd8eee2)
                    : null,
                border: current && day == now.day
                    ? Border.all(color: pine)
                    : null,
              ),
              child: Text(
                '$day',
                style: TextStyle(
                  fontWeight: n > 0 || active ? FontWeight.w800 : null,
                  color: active
                      ? Colors.white
                      : date.isAfter(now)
                      ? Colors.grey
                      : ink,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '이전 달',
                  onPressed: () => setState(
                    () => selected = DateTime(first.year, first.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${first.year}년 ${first.month}월',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '다음 달',
                  onPressed: current
                      ? null
                      : () => setState(
                          () =>
                              selected = DateTime(first.year, first.month + 1),
                        ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final w in '일월화수목금토'.split(''))
                  Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: const TextStyle(fontSize: 12, color: pine),
                      ),
                    ),
                  ),
              ],
            ),
            for (int i = 1 - offset; i <= count; i += 7)
              Row(children: [for (int j = 0; j < 7; j++) cell(i + j)]),
            const Divider(height: 24),
            Text(
              '${selected.month}월 ${selected.day}일  ·  풀이 ${d.total}회  ·  정답 ${d.correct}회  ·  ${d.accuracy}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: pine, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
