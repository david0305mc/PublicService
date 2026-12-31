import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_html_table/flutter_html_table.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'exam_guides.dart';
import 'study.dart';
import 'study_brand.dart';
import 'login_screen.dart';
import 'google_account.dart';
import 'google_account_card.dart';
import 'support_purchase.dart';
import 'support_page.dart';
import 'sync_service.dart';
import 'sync_views.dart';
import 'privacy_links.dart';
import 'app_update.dart';
part 'exam_picker.dart';
part 'home_views.dart';
part 'catalog_views.dart';
part 'shelf_views.dart';
part 'mock_views.dart';
part 'practice_views.dart';
part 'question_text.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GongbuApp());
}

class GongbuApp extends StatefulWidget {
  const GongbuApp({
    super.key,
    this.controller,
    this.googleGateway,
    this.supportStore,
    this.sync,
    this.updateController,
  });
  final StudyController? controller;
  final GoogleAccountGateway? googleGateway;
  final SupportStore? supportStore;
  final SyncService? sync;
  final AppUpdateController? updateController;
  @override
  State<GongbuApp> createState() => _GongbuAppState();
}

class _GongbuAppState extends State<GongbuApp> with WidgetsBindingObserver {
  late final updates = widget.updateController ?? AppUpdateController();
  late final supportPurchase = SupportPurchase(
    widget.supportStore ?? GooglePlaySupportStore(),
  );
  late final SyncService sync = widget.sync ?? SyncService.fromBuild();
  late final GoogleAccountSession googleSession = GoogleAccountSession(
    widget.googleGateway ?? NativeGoogleAccountGateway(),
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(updates.check());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(updates.check());
    if (state == AppLifecycleState.resumed && supportPurchase.store.supported) {
      unawaited(supportPurchase.load());
    }
    if (state == AppLifecycleState.resumed) sync.onForeground();
    if (state == AppLifecycleState.paused) sync.onBackground();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    googleSession.dispose();
    sync.dispose();
    supportPurchase.dispose();
    if (widget.updateController == null) updates.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GoogleAccountScope(
    session: googleSession,
    child: SyncScope(
      sync: sync,
      child: SupportScope(
        purchase: supportPurchase,
        child: AppUpdateScope(
          controller: updates,
          child: MaterialApp(
            title: '스마트 기출',
            debugShowCheckedModeBanner: false,
            builder: (context, child) => AppUpdateNotice(child: child!),
            locale: const Locale('ko'),
            supportedLocales: const [Locale('ko')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(
              useMaterial3: true,
              scaffoldBackgroundColor: paper,
              colorScheme: ColorScheme.fromSeed(seedColor: pine, surface: paper)
                  .copyWith(
                    primary: pine,
                    onSurface: ink,
                    secondaryContainer: const Color(0xFFD7F5E7),
                    onSecondaryContainer: pine,
                  ),
              navigationBarTheme: NavigationBarThemeData(
                backgroundColor: Colors.white,
                elevation: 0,
                height: 72,
                indicatorColor: const Color(0xFFD7F5E7),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final active = states.contains(WidgetState.selected);
                  return TextStyle(
                    fontSize: 12,
                    color: active ? pine : const Color(0xFF536562),
                    fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                  );
                }),
              ),
              appBarTheme: const AppBarTheme(
                centerTitle: false,
                titleSpacing: 20,
                backgroundColor: paper,
                surfaceTintColor: Colors.transparent,
              ),
              cardTheme: CardThemeData(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  side: const BorderSide(color: Color(0xFFE0EAE6)),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  textStyle: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                  minimumSize: const Size(48, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            home: widget.controller == null
                ? const Bootstrap()
                : LoginGate(controller: widget.controller!),
          ),
        ),
      ),
    ),
  );
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  late Future<StudyController> loading = load();
  Future<StudyController> load() async => StudyController.load(
    await SqliteStudyStorage.open(),
    await QuestionBank.load(),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<StudyController>(
    future: loading,
    builder: (context, result) {
      if (result.hasData) return LoginGate(controller: result.data!);
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '스마트 기출',
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    color: pine,
                  ),
                ),
                const SizedBox(height: 20),
                if (result.hasError) ...[
                  const Text(
                    '학습 자료나 기록을 열지 못했습니다.\n기존 기록은 초기화하지 않았습니다.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() => loading = load()),
                    child: const Text('다시 시도'),
                  ),
                ] else
                  const CircularProgressIndicator(),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class LoginGate extends StatefulWidget {
  const LoginGate({super.key, required this.controller});
  final StudyController controller;
  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      final sync = SyncScope.maybeOf(context);
      if (sync != null && sync.enabled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(sync.attach(widget.controller));
        });
      }
      final session = GoogleAccountScope.maybeOf(context);
      if (widget.controller.googleEntryPreferred && session != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(session.restore());
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = GoogleAccountScope.maybeOf(context);
    final sync = SyncScope.maybeOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, ?session, ?sync]),
      builder: (context, _) =>
          !widget.controller.guestEntryAccepted &&
              !(session?.signedIn ?? false) &&
              !(sync?.active ?? false)
          ? (sync?.restoring ?? false)
                ? const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  )
                : LoginScreen(
                    controller: widget.controller,
                    onGuest: widget.controller.continueAsGuest,
                  )
          : widget.controller.needsExamIntro && (sync?.receiving ?? false)
          // The account may already have an exam; do not let a new choice win.
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : widget.controller.needsExamIntro
          ? ExamPicker(
              controller: widget.controller,
              onPicked: (exam) =>
                  widget.controller.configureExam(exam.trackId, exam.sources),
              onSkip: widget.controller.skipExamIntro,
            )
          : Home(
              // Filters chosen for one person's exam do not carry over.
              key: ValueKey(widget.controller.account),
              controller: widget.controller,
            ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key, required this.controller});
  final StudyController controller;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  StudyController get c => widget.controller;
  int tab = 0;
  String? subject;
  int? year;
  String? exam;
  final catalogScroll = ScrollController();
  final catalogFilters = <_Facet, String>{};
  bool searching = false;
  _Layout catalogLayout = _Layout.compact;
  String questionQuery = '';
  final librarySearch = TextEditingController();
  late final textSearch = _TextSearch(c.bank);
  bool includeSamples = false;
  bool starsOnly = false;
  String reviewFilter = 'due';
  // The library and the question finder share one scope.
  ExamScope scope = ExamScope.mine;
  bool reviewOthers = false;
  final shelf = _ShelfOptions();
  late String examKey;
  int reviewBatch = 10;
  void updateView(VoidCallback action) => setState(action);
  @override
  void initState() {
    super.initState();
    examKey = currentExamKey;
    c.addListener(followExam);
  }

  String get currentExamKey {
    final settings = c.state['settings'] as Map;
    return '${c.hasExam}|${settings['trackId']}|${settings['mobileExamSources']}';
  }

  // A new exam, also one from a restored backup, starts with clean filters.
  // The ListenableBuilder in build repaints for the same notification.
  void followExam() {
    if (examKey == currentExamKey) return;
    examKey = currentExamKey;
    scope = ExamScope.mine;
    reviewOthers = false;
    shelf.reset();
    clearFilters();
    searching = false;
    librarySearch.clear();
  }

  void clearFilters() {
    catalogFilters.clear();
    subject = null;
    year = null;
    exam = null;
  }

  @override
  void dispose() {
    c.removeListener(followExam);
    shelf.search.dispose();
    shelf.scroll.dispose();
    catalogScroll.dispose();
    librarySearch.dispose();
    textSearch.dispose();
    super.dispose();
  }

  Future<void> perform(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_failure(error, '저장하지 못했습니다. 다시 시도해 주세요.'))),
        );
      }
    }
  }

  void openReader() {
    if (!c.canResume) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('문항 자료가 변경되었습니다. 새 학습을 시작해 주세요.')),
      );
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => Reader(controller: c)));
  }

  Future<void> begin(
    List<Question> questions, {
    String? label,
    String mode = 'practice',
  }) async {
    if (c.busy) return;
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('선택한 범위에 문제가 없습니다.')));
      return;
    }
    // An unfinished paper returns afterwards, and quick sets are disposable.
    final open = c.session;
    if (open != null &&
        !(mode == 'quick' &&
            (open['paperId'] != null || open['mode'] == 'quick'))) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('새 학습을 시작할까요?'),
          content: const Text('앱의 이어 풀기 목록이 바뀝니다. 이미 저장한 풀이 기록은 유지됩니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('새로 시작'),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }
    await perform(() async {
      await c.start(questions, label: label, mode: mode);
      if (mounted) openReader();
    });
  }

  Iterable<Question> get candidates => c.bank.questions.where(
    (q) =>
        c.inExamScope(q, scope) &&
        (subject == null || q.subject == subject) &&
        (year == null || q.year == year) &&
        (exam == null || q.data['examType'] == exam) &&
        (includeSamples || q.official) &&
        (!starsOnly || c.bookmarks.contains(q.id)),
  );
  // Reading every exam's text would undo the split, so a full-text search
  // needs a subject, an exam, bookmarks or my exam to narrow it.
  bool get textScopeChosen => subject != null || exam != null || starsOnly;
  bool get textInMyExam =>
      !textScopeChosen && c.hasExam && scope == ExamScope.mine;
  void searchText() => textSearch.search(
    questionQuery.toLowerCase(),
    textScopeChosen || textInMyExam ? candidates.toList() : const [],
  );
  List<Question> get filtered =>
      candidates
          .where(
            (q) =>
                questionQuery.isEmpty ||
                q.matchesIndex(questionQuery.toLowerCase()) ||
                textSearch.matches.contains(q.id),
          )
          .toList()
        ..sort(
          (a, b) => b.year.compareTo(a.year) != 0
              ? b.year.compareTo(a.year)
              : a.id.compareTo(b.id),
        );
  List<Question> get wrong => c.bank.questions
      .where((q) => c.progress[q.id]?['correct'] == false)
      .toList();
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: c, builder: (context, _) => homeScaffold());

  Widget homeScaffold() {
    final due = c.dueQuestions();
    final reviewToday = due.where(c.matchesMyExam).toList();
    final saved = c.savedPapers;
    final unfinished = saved
        .where(
          (p) => c.paperCheckpoint(p) != null && c.paperStatus(p) == '풀이 중',
        )
        .length;
    Widget countedIcon(IconData icon, int count) =>
        count == 0 ? Icon(icon) : Badge.count(count: count, child: Icon(icon));
    final compact =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        340;
    final status = storageLabel(context, c);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: tab == 2 && shelf.editing
            ? Text('${shelf.selected.length}권 선택')
            : tab == 1 || tab == 2
            ? catalogTitle(isShelf: tab == 2)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  ['스마트 기출', '기출문제', '내 책장', '복습', '마이페이지'][tab],
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
        actions: tab == 2
            ? shelfActions(saved)
            : tab == 1
            ? [if (!searching) catalogShortcuts(), catalogSearchButton()]
            : [
                Tooltip(
                  message: '$status · 마이페이지',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => setState(() => tab = 4),
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.person_outline,
                            size: 19,
                            color: pine,
                          ),
                          if (!compact) ...[
                            const SizedBox(width: 4),
                            Text(
                              status,
                              style: const TextStyle(fontSize: 12, color: pine),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 10, right: 12),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFECEF),
                      foregroundColor: const Color(0xFFA02B49),
                      side: const BorderSide(color: Color(0xFFF0ABB9)),
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SupportPage(purchase: SupportScope.of(context)),
                      ),
                    ),
                    icon: const Icon(Icons.favorite_rounded, size: 17),
                    label: Text(compact ? '후원' : '후원하기'),
                  ),
                ),
              ],
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: IndexedStack(
              index: tab,
              children: [
                dashboardV2(reviewToday, due.length - reviewToday.length),
                libraryV2(),
                shelfV2(saved),
                review(due),
                settings(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() {
          if (tab == 2 && value != 2) shelf.endEdit();
          tab = value;
        }),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: '홈',
          ),
          NavigationDestination(
            icon: Icon(Icons.manage_search_outlined),
            selectedIcon: Icon(Icons.manage_search_rounded),
            label: '기출문제',
          ),
          NavigationDestination(
            icon: countedIcon(Icons.collections_bookmark_outlined, unfinished),
            selectedIcon: countedIcon(Icons.collections_bookmark, unfinished),
            label: '내 책장',
          ),
          NavigationDestination(
            icon: countedIcon(Icons.history_rounded, reviewToday.length),
            label: '복습',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '마이페이지',
          ),
        ],
      ),
    );
  }

  Widget heading(String eyebrow, String title, String description) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: pine,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          description,
          style: TextStyle(color: Colors.grey.shade700, height: 1.6),
        ),
      ],
    ),
  );
  Widget panel(Widget child) => Card(
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
  Widget practice({StateSetter? update}) {
    void refresh(VoidCallback action) {
      (update ?? setState)(action);
      searchText();
    }

    final pool = filtered;
    final inScope = c.bank.questions
        .where((q) => c.inExamScope(q, scope))
        .toList();
    final subjects = inScope.map((q) => q.subject).toSet();
    final years =
        inScope.map((q) => q.year).where((y) => y > 0).toSet().toList()
          ..sort((a, b) => b.compareTo(a));
    final exams =
        inScope
            .map((q) => q.data['examType'] as String?)
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        heading('PRACTICE', '한 문제씩, 확실하게', '공식 최종정답을 기준으로 채점합니다.'),
        if (c.hasExam) ...[scopeChips(refresh), const SizedBox(height: 14)],
        DropdownButtonFormField<String>(
          key: ValueKey('subject $examKey $scope'),
          initialValue: subject ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: '과목'),
          items: [
            const DropdownMenuItem(value: '', child: Text('전체 과목')),
            ...c.bank.subjects
                .where((s) => subjects.contains(s['id']))
                .map(
                  (s) => DropdownMenuItem(
                    value: s['id'] as String,
                    child: Text(s['name'] as String),
                  ),
                ),
          ],
          onChanged: (v) => refresh(() => subject = v == '' ? null : v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey('year $examKey $scope'),
          initialValue: year ?? 0,
          decoration: const InputDecoration(labelText: '출제 연도'),
          items: [
            const DropdownMenuItem(value: 0, child: Text('전체 연도')),
            ...years.map((y) => DropdownMenuItem(value: y, child: Text('$y년'))),
          ],
          onChanged: (v) => refresh(() => year = v == 0 ? null : v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('exam $examKey $scope'),
          initialValue: exam ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: '시행처'),
          items: [
            const DropdownMenuItem(value: '', child: Text('전체 시행처')),
            ...exams.map(
              (id) => DropdownMenuItem(
                value: id,
                child: Text(
                  c.bank.questions
                              .firstWhere((q) => q.data['examType'] == id)
                              .data['examName']
                          as String? ??
                      id,
                ),
              ),
            ),
          ],
          onChanged: (v) => refresh(() => exam = v == '' ? null : v),
        ),
        const SizedBox(height: 12),
        TextField(
          decoration: const InputDecoration(
            hintText: '지문·단원 검색',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => refresh(() => questionQuery = v),
        ),
        if (questionQuery.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: textSearch.failed
                ? Row(
                    children: [
                      const Expanded(child: Text('지문을 찾는 중 자료를 열지 못했습니다.')),
                      TextButton(
                        onPressed: searchText,
                        child: const Text('다시 시도'),
                      ),
                    ],
                  )
                : Text(
                    textSearch.searching
                        ? '지문 전체에서 찾는 중…'
                        : textScopeChosen
                        ? '고른 범위의 지문 전체에서 찾았어요.'
                        : textInMyExam
                        ? '내 시험(${c.examTitle})의 지문 전체에서 찾았어요.'
                        : '단원과 지문 앞부분에서 찾았어요. 과목이나 시행처를 고르면 지문 전체에서 찾습니다.',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
          ),
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('예제 포함'),
              selected: includeSamples,
              onSelected: (v) => refresh(() => includeSamples = v),
            ),
            FilterChip(
              label: const Text('즐겨찾기만'),
              selected: starsOnly,
              onSelected: (v) => refresh(() => starsOnly = v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: c.busy || pool.isEmpty
              ? null
              : () => begin(pool.take(20).toList()),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(
            '${pool.length}문항 중 ${pool.length < 20 ? pool.length : 20}문항 풀기',
          ),
        ),
        const SizedBox(height: 20),
        if (pool.isEmpty) const Text('조건에 맞는 문제가 없습니다.'),
        ...pool.take(40).map(questionTile),
        if (pool.length > 40)
          const Text('미리보기는 40문항까지 표시합니다. 과목·연도·시행처로 범위를 좁혀 주세요.'),
      ],
    );
  }

  Widget questionTile(Question q) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      title: Text(q.preview, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          '${q.official ? '기출' : '자체 예제'} · ${c.bank.subjectName(q.subject)}\n${q.label}',
        ),
      ),
      trailing: IconButton(
        tooltip: '즐겨찾기',
        onPressed: c.busy ? null : () => perform(() => c.star(q.id)),
        icon: Icon(
          c.bookmarks.contains(q.id) ? Icons.bookmark : Icons.bookmark_border,
          color: pine,
        ),
      ),
      onTap: c.busy ? null : () => begin([q]),
    ),
  );
  Widget review(List<Question> due) {
    // Every list is split the same way, so hidden records are always counted.
    final all = {
      'wrong': wrong,
      'due': due,
      'star': c.bank.questions
          .where((q) => c.bookmarks.contains(q.id))
          .toList(),
    };
    final shown = {
      for (final e in all.entries)
        e.key: reviewOthers ? e.value : e.value.where(c.matchesMyExam).toList(),
    };
    final pool = shown[reviewFilter]!;
    final others = all[reviewFilter]!.where((q) => !c.matchesMyExam(q)).length;
    final batch = pool.take(reviewBatch).toList();
    final minutes = c.reviewMinutes(batch.length);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        heading('REVIEW', '다시 보면, 내 것이 돼요', '오답과 복습할 문제를 모았어요.'),
        if (c.hasExam)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              reviewOthers ? '모든 시험' : c.examTitle,
              style: const TextStyle(fontWeight: FontWeight.w700, color: pine),
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final entry in {
              'wrong': '오답 ${shown['wrong']!.length}',
              'due': '오늘 복습 ${shown['due']!.length}',
              'star': '즐겨찾기 ${shown['star']!.length}',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: reviewFilter == entry.key,
                onSelected: (_) => setState(() => reviewFilter = entry.key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final count in [5, 10, 20])
              ChoiceChip(
                label: Text('$count문제씩'),
                selected: reviewBatch == count,
                onSelected: (_) => setState(() => reviewBatch = count),
              ),
          ],
        ),
        if (reviewOthers || others > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => reviewOthers = !reviewOthers),
              child: Text(reviewOthers ? '내 시험만 보기' : '다른 시험 $others문제 보기'),
            ),
          ),
        Text(
          '이번에 ${batch.length}문제${minutes == null ? '' : ' · 예상 약 $minutes분'}',
          style: const TextStyle(color: pine),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: pool.isEmpty || c.busy
              ? null
              : () => begin(batch, label: '복습', mode: 'review'),
          child: const Text('복습 시작하기'),
        ),
        const SizedBox(height: 20),
        if (pool.isEmpty)
          panel(
            const Text(
              '아직 모인 문제가 없어요.\n문제를 풀면 복습할 내용이 여기에 쌓입니다.',
              style: TextStyle(height: 1.7),
            ),
          ),
        ...pool.map(questionTile),
      ],
    );
  }

  Widget stats() {
    final attempts = c.attempts;
    final correct = attempts.where((a) => a['correct'] == true).length;
    final now = DateTime.now();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        heading('MY PROGRESS', '쌓인 노력은 사라지지 않아요', '이 기기에 저장된 학습 기록입니다.'),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${attempts.length}번의 연습',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '학습한 문제 ${c.progress.length}개 · 정답률 ${attempts.isEmpty ? '—' : '${(100 * correct / attempts.length).round()}%'}',
              ),
              const SizedBox(height: 12),
              Text(
                '포인트 이번 주 ${c.pointsInWeek(now)}P · 누적 ${c.points}P',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '오늘 +${c.pointsOn(dayKey(now))}P · 지난주 ${c.pointsLastWeek(now)}P',
              ),
              const SizedBox(height: 4),
              const Text(
                '정답을 맞히면 1P, 같은 문제는 하루에 한 번만 쌓여요. 주간 포인트는 월요일에 새로 시작하고 누적 포인트는 계속 쌓여요.',
              ),
            ],
          ),
        ),
        ...c.bank.subjects.map((s) {
          final ids = c.bank.questions
              .where((q) => q.subject == s['id'])
              .map((q) => q.id)
              .toSet();
          final done = ids.where(c.progress.containsKey).length;
          return panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text('$done / ${ids.length}'),
                  ],
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: ids.isEmpty ? 0 : done / ids.length,
                  borderRadius: BorderRadius.circular(5),
                  minHeight: 6,
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Future<void> backup(BuildContext anchorContext) async {
    try {
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/gongbu-${dayKey(DateTime.now())}.json',
      );
      await file.writeAsString(c.export(), flush: true);
      await c.markBackupCreated();
      if (!anchorContext.mounted) return;
      final box = anchorContext.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: '스마트 기출 학습 기록 백업',
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('백업 파일을 공유하지 못했습니다.')));
      }
    }
  }

  Future<void> restore() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: '스마트 기출 백업 JSON',
            extensions: ['json'],
            uniformTypeIdentifiers: ['public.json'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 20 * 1024 * 1024) {
        throw const FormatException('20MB 이하의 백업을 선택해 주세요.');
      }
      final text = await file.readAsString();
      final incoming = parseState(text);
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('백업 기록을 어떻게 가져올까요?'),
          content: Text(
            '현재 풀이 ${c.attempts.length}건 · 백업 풀이 ${(incoming['attempts'] as List).length}건\n\n합치기를 선택하면 중복 풀이를 제외하고 기록을 함께 보관합니다. 교체를 선택하면 백업 내용으로 바뀝니다. 작업 전 기록은 기기에 보관합니다.${c.account == null ? '' : '\n\n이 기록은 로그인한 계정의 기록입니다. 가져온 결과가 계정과 다른 기기에도 반영됩니다.'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'replace'),
              child: const Text('백업으로 교체'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'merge'),
              child: const Text('현재 기록과 합치기'),
            ),
          ],
        ),
      );
      if (action == null) return;
      if (action == 'merge') {
        await c.mergeBackup(text);
      } else {
        await c.change((s) {
          final previous = withoutRecovery(s);
          s.clear();
          s.addAll(incoming);
          s['mobileBeforeRestore'] = previous;
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              action == 'merge' ? '기존 기록과 백업을 합쳤습니다.' : '학습 기록을 가져왔습니다.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message.toString()
                  : '기록을 가져오지 못했습니다. 기존 기록을 유지합니다.',
            ),
          ),
        );
      }
    }
  }

  Widget settings() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      heading('MY PAGE', '나의 학습 공간', '내 시험과 학습 기록을 한곳에서 관리해요.'),
      profileCardV2(),
      summaryPanelV2(),
      if ((GoogleAccountScope.maybeOf(context)?.signedIn ?? false) ||
          (SyncScope.maybeOf(context)?.active ?? false))
        panel(GoogleAccountCard(controller: c))
      else if (c.account != null)
        panel(const SignedOutAccountCard())
      else
        panel(
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.person_outline, color: pine),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '게스트로 학습 중',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                '회원가입 없이 바로 학습할 수 있어요.\n풀이·복습·즐겨찾기는 이 기기에 저장됩니다.',
                style: TextStyle(height: 1.7),
              ),
              SizedBox(height: 8),
              Text(
                '앱 삭제·기기 분실 시 별도 백업이 없으면 기록을 복구하기 어렵습니다. 다른 기기로 자동 동기화되지는 않아요.',
                style: TextStyle(height: 1.7),
              ),
            ],
          ),
        ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '하루 목표',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            goalChoices(),
          ],
        ),
      ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '학습 기록 백업',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              backupLabelV2,
              style: const TextStyle(color: pine, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              '웹사이트의 JSON 백업을 가져올 수 있어요. 앱 삭제나 기기 변경 전에는 백업을 보관해 주세요.',
              style: TextStyle(height: 1.7),
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) => OutlinedButton.icon(
                onPressed: c.busy ? null : () => backup(context),
                icon: const Icon(Icons.ios_share),
                label: const Text('백업 파일 내보내기'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: c.busy ? null : restore,
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('백업 가져오기'),
            ),
            if (c.state['mobileBeforeRestore'] != null)
              TextButton(
                onPressed: c.busy
                    ? null
                    : () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('가져오기 전 기록으로 돌아갈까요?'),
                            content: const Text(
                              '현재 기록을 교체합니다. 필요한 경우 먼저 백업을 내보내 주세요.',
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
                          await perform(
                            () => c.restore(
                              jsonEncode(c.state['mobileBeforeRestore']),
                            ),
                          );
                        }
                      },
                child: const Text('가져오기 전 기록으로 되돌리기'),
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
                              '합친 뒤 추가한 기록도 바뀝니다. 필요한 경우 먼저 백업을 내보내 주세요.${c.account == null ? '' : ' 로그인한 계정과 다른 기기에도 반영됩니다.'}',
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
          ],
        ),
      ),
      if (!(SyncScope.maybeOf(context)?.active ?? false))
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '나중에 계정으로 기록 이어가기',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                SyncScope.maybeOf(context)?.enabled ?? false
                    ? '로그인하면 복습 상태·학습 포인트·즐겨찾기·내 시험 설정·모의고사 점수가 계정에 저장됩니다. 풀이 이력과 이어 풀기는 이 기기에만 남아요.'
                    : '로그인 방법 보기에서 이 기기의 로그인 옵션을 확인할 수 있어요. 클라우드 동기화와 기존 기록 합치기는 준비 중이며, 지금은 서버로 자동 전송되지 않습니다.',
                style: const TextStyle(height: 1.7),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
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
            ],
          ),
        ),
      if (AppUpdateScope.maybeOf(context) != null)
        panel(const AppUpdateSettings()),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '개인정보 보호',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '개인정보 처리와 학습 기록 보관·삭제 방법을 확인할 수 있어요. 온라인에서 열립니다.',
              style: TextStyle(height: 1.7),
            ),
            const SizedBox(height: 12),
            const PrivacyLinks(),
          ],
        ),
      ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '자료 안내',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '스마트 기출은 정부 기관의 공식 앱이 아닙니다.\n기출 원문·공식 최종정답과 자체 해설을 구분합니다. 자체 해설은 전문 감수 완료를 뜻하지 않습니다.\n일부 문자 전사 문항은 표·그림 확인에 공식 원본이 필요합니다. 원본 링크는 온라인에서 열립니다.\n한능검 자료의 상업 이용 권한 확인은 미완료입니다.',
              style: TextStyle(height: 1.8),
            ),
            const SizedBox(height: 12),
            Text('자료 ${c.bank.version}', style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    ],
  );
}

Future<void> openSource(String? value) async {
  final uri = Uri.tryParse(value ?? '');
  if (uri == null || uri.scheme != 'https') {
    throw const FormatException('열 수 없는 주소입니다.');
  }
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    throw StateError('주소를 열지 못했습니다.');
  }
}

class PaperHtml extends StatelessWidget {
  const PaperHtml(this.html, {super.key});
  final String html;
  @override
  Widget build(BuildContext context) => Html(
    data: html,
    extensions: [
      // flutter_html's built-in details tile requires Flutter Material's
      // localizations. Use the same material_ui tile as the result screen.
      TagExtension(
        tagsToExtend: {'details'},
        builder: (extension) {
          final details = extension.element!.clone(true);
          final summary = details.querySelector('summary');
          summary?.remove();
          return ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(summary?.text ?? '자세히 보기'),
            children: [PaperHtml(details.innerHtml)],
          );
        },
      ),
      TagExtension(
        tagsToExtend: {'math'},
        builder: (extension) => Semantics(
          label: extension.attributes['aria-label'],
          // Keep long inline formulas readable without shrinking the symbols.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Math.tex(
              extension.attributes['data-tex'] ?? '',
              mathStyle: MathStyle.text,
              textStyle: const TextStyle(fontSize: 17),
              onErrorFallback: (_) =>
                  Text(extension.attributes['aria-label'] ?? '수식 표시 오류'),
            ),
          ),
        ),
      ),
      TagWrapExtension(
        tagsToWrap: {'table'},
        builder: (child) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: child,
        ),
      ),
      const TableHtmlExtension(),
      TagExtension(
        tagsToExtend: {'img'},
        builder: (extension) {
          final src = (extension.attributes['src'] ?? '').replaceFirst(
            RegExp(r'^/'),
            '',
          );
          if (!RegExp(r'^images/(?:[a-z0-9_-]+/)*[a-z0-9_-]+\.webp$')
              .hasMatch(src)) {
            return const Text('이미지를 표시할 수 없습니다.');
          }
          final alt = extension.attributes['alt'] ?? '원본 도면';
          final inline = RegExp(r'height:([0-9.]+)em')
              .firstMatch(extension.attributes['style'] ?? '');
          final inlineHeight = inline == null
              ? null
              : (double.parse(inline.group(1)!).clamp(0.7, 5) *
                    MediaQuery.textScalerOf(context).scale(17));
          return Semantics(
            label: '$alt, 눌러서 확대',
            button: true,
            child: InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => Dialog.fullscreen(
                  child: Scaffold(
                    appBar: AppBar(title: Text(alt)),
                    body: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 6,
                      child: Center(
                        child: Image.asset(
                          'assets/bank/$src',
                          semanticLabel: alt,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (MediaQuery.sizeOf(context).width - 80).clamp(
                    80,
                    720,
                  ),
                ),
                child: Image.asset(
                  'assets/bank/$src',
                  semanticLabel: alt,
                  height: inlineHeight,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Text('$alt · 이미지를 열지 못했습니다.'),
                ),
              ),
            ),
          );
        },
      ),
    ],
    style: {
      'body': Style(
        margin: Margins.zero,
        fontSize: FontSize(17),
        lineHeight: const LineHeight(1.65),
      ),
      'h1': Style(fontSize: FontSize(19), fontWeight: FontWeight.w700),
      'button': Style(padding: HtmlPaddings.zero, margin: Margins.zero),
      'figcaption': Style(fontSize: FontSize(12), color: Colors.grey.shade600),
      'u': Style(textDecoration: TextDecoration.underline),
      'li': Style(padding: HtmlPaddings.only(bottom: 8)),
    },
  );
}

class Reader extends StatelessWidget {
  const Reader({super.key, required this.controller});
  final StudyController controller;
  @override
  Widget build(BuildContext context) => _QuestionTextGate(
    bank: controller.bank,
    questions: controller.canResume ? controller.sessionQuestions : const [],
    title: '문제 풀이',
    builder: (_) => _ReaderView(controller: controller),
  );
}

class _ReaderView extends StatefulWidget {
  const _ReaderView({required this.controller});
  final StudyController controller;
  @override
  State<_ReaderView> createState() => _ReaderViewState();
}

class _ReaderViewState extends State<_ReaderView> with WidgetsBindingObserver {
  StudyController get c => widget.controller;
  int? selected;
  String confidence = 'sure';
  final scroll = ScrollController();
  final questionClock = Stopwatch();
  String? clockQuestionId;
  bool foreground = true;
  bool submitting = false;
  _PracticeResult? completed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  bool get currentGraded {
    final current = c.session;
    return current == null ||
        current['answers'][current['ids'][current['index']]] != null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && !currentGraded && !submitting) {
      questionClock.start();
    } else {
      questionClock.stop();
    }
  }

  Future<void> submitAnswer(Question question) async {
    if (selected == null || submitting) return;
    submitting = true;
    questionClock.stop();
    try {
      await c.answer(
        question,
        selected!,
        confidence,
        elapsedMs: questionClock.elapsedMilliseconds,
      );
    } catch (_) {
      if (foreground) questionClock.start();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('채점 기록을 저장하지 못했습니다. 다시 시도해 주세요.')),
        );
      }
    } finally {
      submitting = false;
    }
  }

  Future<void> reportQuestion(Question question) async {
    final draft = await showDialog<_ReportDraft>(
      context: context,
      builder: (_) => _QuestionReportDialog(
        label: '${question.label} · ${c.bank.subjectName(question.subject)}',
      ),
    );
    if (draft == null || !mounted) return;
    final text =
        '스마트 기출 0.2.0 문항 확인 요청\n유형: ${draft.category}\n${question.label} · ${c.bank.subjectName(question.subject)} · 책형 ${question.data['booklet'] ?? '—'}\n문항 ID: ${question.id}\n내용: ${draft.comment}\n문제 출처: ${question.data['sourceUrl'] ?? '자체 예제'}\n최종정답 출처: ${question.data['answerSourceUrl'] ?? '해당 없음'}';
    await perform(() async {
      if (draft.action == 'copy') {
        await Clipboard.setData(ClipboardData(text: text));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('제보 내용을 복사했어요. 전달할 곳에 붙여넣어 주세요.')),
          );
        }
      } else {
        final box = context.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            text: text,
            subject: '스마트 기출 문항 확인 요청',
            sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    questionClock.stop();
    scroll.dispose();
    super.dispose();
  }

  Future<void> perform(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_failure(error, '처리하지 못했습니다. 기록을 확인한 뒤 다시 시도해 주세요.')),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      // A finished set can bring back the paper that was open before it.
      if (c.session == null || completed != null) {
        final result = completed;
        if (result == null) {
          return Scaffold(appBar: AppBar(title: const Text('학습 종료')));
        }
        return _PracticeSummary(
          result: result,
          retry: c.busy
              ? null
              : () => perform(() async {
                  await c.start(
                    result.wrong,
                    label: '오답 다시 풀기',
                    mode: 'review',
                  );
                  if (mounted) setState(() => completed = null);
                }),
        );
      }
      if (!c.canResume) {
        return Scaffold(
          appBar: AppBar(title: const Text('자료 확인 필요')),
          body: const Center(child: Text('문항이 변경되었습니다. 새 학습을 시작해 주세요.')),
        );
      }
      final current = c.session!;
      final index = current['index'] as int;
      final q = c.bank.byId[current['ids'][index]]!;
      final saved = current['answers'][q.id];
      final graded = saved != null;
      if (clockQuestionId != q.id) {
        clockQuestionId = q.id;
        questionClock.reset();
        if (!graded && q.key.isNotEmpty && foreground) questionClock.start();
      }
      final answer = graded ? saved['answer'] as int : selected;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            '${c.bank.subjectName(q.subject)} · ${index + 1}/${current['ids'].length}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            IconButton(
              tooltip: '문항 오류 제보',
              onPressed: () => reportQuestion(q),
              icon: const Icon(Icons.flag_outlined),
            ),
            IconButton(
              tooltip: '즐겨찾기',
              onPressed: c.busy ? null : () => perform(() => c.star(q.id)),
              icon: Icon(
                c.bookmarks.contains(q.id)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.all(20),
                children: [
                  LinearProgressIndicator(
                    value: (index + 1) / current['ids'].length,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    q.official
                        ? '공식 기출 · ${q.label}'
                        : '스마트 기출 자체 예제 · 실제 기출이 아닙니다',
                    style: const TextStyle(
                      color: pine,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '책형 ${q.data['booklet'] ?? '—'} · ${q.data['unit'] ?? ''}${q.data['points'] != null ? ' · ${q.data['points']}점' : ''}',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                  ),
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: PaperHtml(q.presentation.stem),
                    ),
                  ),
                  if (q.official && !q.structured)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        '표·그림·기호가 필요한 경우 아래 공식 원본에서 확인해 주세요.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ),
                  _AnswerChoices(
                    question: q,
                    selected: answer,
                    correct: graded ? q.key : null,
                    onSelect: graded || q.key.isEmpty || c.busy
                        ? null
                        : (i) => setState(() => selected = i),
                  ),
                  if (!graded && q.key.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('얼마나 확신하나요?'),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in {
                          'sure': '확실해요',
                          'unsure': '헷갈려요',
                          'unknown': '모르겠어요',
                        }.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: confidence == entry.key,
                            onSelected: c.busy
                                ? null
                                : (_) => setState(() => confidence = entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: selected == null || c.busy
                          ? null
                          : () => submitAnswer(q),
                      child: Text(c.busy ? '기록 저장 중…' : '채점하기'),
                    ),
                  ],
                  if (graded || q.key.isEmpty) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              q.key.isEmpty
                                  ? '정답 없음 · 채점 제외'
                                  : saved['correct'] == true
                                  ? '정답이에요!'
                                  : '다시 익혀볼까요?',
                              style: const TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                color: pine,
                              ),
                            ),
                            if (graded && saved['correct'] == true) ...[
                              const SizedBox(height: 4),
                              Text(
                                c.earnedPoint(saved as Map)
                                    ? '학습 포인트 +1P'
                                    : '이 문제의 오늘 포인트는 이미 받았어요',
                                style: const TextStyle(
                                  color: pine,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              '공식 최종정답: ${q.key.isEmpty ? '채점 제외' : q.key.map((i) => '${i + 1}번').join(' 또는 ')}',
                            ),
                            const Divider(height: 30),
                            _Explanation(q),
                          ],
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: c.busy
                          ? null
                          : () => perform(() async {
                              final result = index + 1 == current['ids'].length
                                  ? _PracticeResult(c.sessionQuestions, current)
                                  : null;
                              await c.next();
                              completed = result;
                              clockQuestionId = null;
                              questionClock.stop();
                              if (mounted) {
                                setState(() {
                                  selected = null;
                                  confidence = 'sure';
                                });
                                if (scroll.hasClients) scroll.jumpTo(0);
                              }
                            }),
                      child: Text(
                        index + 1 == current['ids'].length ? '학습 마치기' : '다음 문제',
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    '출처: ${q.data['source'] ?? '스마트 기출'} · 최종정답 발표 ${q.data['answerPublished'] ?? '—'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => perform(
                          () => openSource(q.data['sourceUrl'] as String?),
                        ),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('문제 원본'),
                      ),
                      TextButton.icon(
                        onPressed: () => perform(
                          () =>
                              openSource(q.data['answerSourceUrl'] as String?),
                        ),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('공식 최종정답'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
