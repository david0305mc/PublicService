import 'dart:math' show Random;
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_html_table/flutter_html_table.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'exam_guides.dart';
import 'driving_mock.dart';
import 'hann_papers.dart';
import 'hann_notes.dart';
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
part 'my_page.dart';
part 'tablet_views.dart';
part 'catalog_views.dart';
part 'shelf_views.dart';
part 'review_views.dart';
part 'mock_views.dart';
part 'driving_mock_views.dart';
part 'practice_views.dart';
part 'phone_reader.dart';
part 'question_text.dart';
part 'hann_views.dart';
part 'hann_practice.dart';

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
  Future<StudyController> load() async {
    final storage = await SqliteStudyStorage.open();
    var bank = await QuestionBank.load();
    try {
      bank = await bank.restoreHann();
    } on Exception {
      // The built-in bank remains available if device storage is unavailable.
    }
    return StudyController.load(storage, bank);
  }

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
  final revisions = _ReviewOptions();
  // The library and the question finder share one scope.
  ExamScope scope = ExamScope.mine;
  final shelf = _ShelfOptions();
  String? tabletPaperId, tabletReviewId;
  late String examKey;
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
    revisions.reset();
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
    revisions.search.dispose();
    revisions.scroll.dispose();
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
    final tablet = _isTablet(context);
    void selectTab(int value) => setState(() {
      if (tab == 2 && value != 2) shelf.endEdit();
      tab = value;
    });
    final destinations = <NavigationDestination>[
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
    ];
    final content = IndexedStack(
      index: tab,
      children: [
        dashboardV2(reviewToday, due.length - reviewToday.length),
        libraryV2(),
        shelfV2(saved),
        review(),
        settings(),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: tab == 2 && shelf.editing
            ? Text('${shelf.selected.length}권 선택')
            : tab == 1 || tab == 2 || tab == 3
            ? catalogTitle()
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
        actions: tab == 3
            ? [reviewSearchButton()]
            : tab == 2
            ? shelfActions(saved)
            : tab == 1
            ? [if (!searching) catalogShortcuts(), catalogSearchButton()]
            : [
                if (tab != 4)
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
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: pine,
                                ),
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
        child: tablet
            ? Row(
                children: [
                  NavigationRail(
                    scrollable: true,
                    groupAlignment: -0.9,
                    selectedIndex: tab,
                    onDestinationSelected: selectTab,
                    labelType: NavigationRailLabelType.all,
                    indicatorColor: const Color(0xffd8f3e8),
                    destinations: [
                      for (final d in destinations)
                        NavigationRailDestination(
                          icon: d.icon,
                          selectedIcon: d.selectedIcon,
                          label: Text(
                            d.label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1440),
                        child: content,
                      ),
                    ),
                  ),
                ],
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: content,
                ),
              ),
      ),
      bottomNavigationBar: tablet
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: selectTab,
              destinations: destinations,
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
          final picker = _ZoomPicker.maybeOf(context);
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
                    bottomNavigationBar: picker?.bar(),
                    body: picker != null
                        ? LayoutBuilder(
                            builder: (context, box) => InteractiveViewer(
                              constrained: false,
                              alignment: Alignment.topLeft,
                              maxScale: 6,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: box.maxHeight,
                                  minWidth: box.maxWidth,
                                  maxWidth: box.maxWidth,
                                ),
                                child: Image.asset(
                                  'assets/bank/$src',
                                  semanticLabel: alt,
                                  fit: BoxFit.fitWidth,
                                ),
                              ),
                            ),
                          )
                        : InteractiveViewer(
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
                  maxWidth:
                      (MediaQuery.sizeOf(context).width -
                              (picker == null ? 80 : 28))
                          .clamp(80, 720),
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
      if (mounted && !_isTablet(context) && scroll.hasClients) scroll.jumpTo(0);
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
      final graded = saved != null || q.autoCredit;
      if (clockQuestionId != q.id) {
        clockQuestionId = q.id;
        questionClock.reset();
        if (!graded && q.key.isNotEmpty && foreground) questionClock.start();
      }
      final answer = saved != null ? saved['answer'] as int : selected;
      final prompt = <Widget>[
        LinearProgressIndicator(
          value: (index + 1) / current['ids'].length,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 20),
        Text(
          q.official ? '공식 기출 · ${q.label}' : '스마트 기출 자체 예제 · 실제 기출이 아닙니다',
          style: const TextStyle(color: pine, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          '책형 ${q.data['booklet'] ?? '—'} · ${q.hannPaper != null ? c.bank.subjectName(q.subject) : q.data['unit'] ?? ''}${q.data['points'] != null ? ' · ${q.data['points']}점' : ''}',
          style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: _questionStem(q),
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
      ];
      final nextButton = FilledButton(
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
        child: Text(index + 1 == current['ids'].length ? '학습 마치기' : '다음 문제'),
      );
      final phone = !_isTablet(context);
      final choices = _AnswerChoices(
        question: q,
        selected: answer,
        correct: graded ? q.key : null,
        onSelect: graded || q.key.isEmpty || c.busy
            ? null
            : (i) => setState(() => selected = i),
      );
      final gradeButton = FilledButton(
        onPressed: selected == null || c.busy ? null : () => submitAnswer(q),
        child: Text(c.busy ? '기록 저장 중…' : '채점하기'),
      );
      final responses = <Widget>[
        choices,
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
          gradeButton,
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
                    q.autoCredit
                        ? '전원 정답 · ${q.data["points"]}점'
                        : q.key.isEmpty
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
                  if (!q.autoCredit && graded && saved['correct'] == true) ...[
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
                    q.autoCredit
                        ? '응답하지 않아도 정답으로 인정됩니다.'
                        : '공식 최종정답: ${q.key.isEmpty ? '채점 제외' : q.key.map((i) => '${i + 1}번').join(' 또는 ')}',
                  ),
                  const Divider(height: 30),
                  _Explanation(q),
                ],
              ),
            ),
          ),
          nextButton,
        ],
      ];
      final sources = <Widget>[
        const SizedBox(height: 20),
        Text(
          '출처: ${q.data['source'] ?? '스마트 기출'} · 최종정답 발표 ${q.data['answerPublished'] ?? '—'}',
          style: const TextStyle(fontSize: 12),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () =>
                  perform(() => openSource(q.data['sourceUrl'] as String?)),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('문제 원본'),
            ),
            TextButton.icon(
              onPressed: () => perform(
                () => openSource(q.data['answerSourceUrl'] as String?),
              ),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('공식 최종정답'),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ];
      return Scaffold(
        appBar: AppBar(
          title: Text(
            '${c.bank.subjectName(q.subject)} · ${index + 1}/${current['ids'].length}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            if (phone) _ReaderSizeButton(c),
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
        bottomNavigationBar: phone
            ? _PhoneActions(
                done: graded || q.key.isEmpty,
                button: graded || q.key.isEmpty ? nextButton : gradeButton,
                numbers: q.presentation.choices.isEmpty ? choices : null,
                confidence: confidence,
                change: (v) => setState(() => confidence = v),
              )
            : null,
        body: phone
            ? _PhonePaper(
                key: ValueKey((q.id, graded)),
                controller: c,
                q: q,
                saved: saved,
                choices: choices,
                sources: sources,
                progress: (index + 1) / current['ids'].length,
                scroll: scroll,
              )
            : SafeArea(
                top: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _twoPanes(context) ? 1440 : 800,
                    ),
                    child: _twoPanes(context)
                        ? _TabletPair(
                            left: ListView(
                              key: ValueKey('stem-${q.id}'),
                              primary: false,
                              padding: const EdgeInsets.all(20),
                              children: [...prompt, ...sources],
                            ),
                            right: ListView(
                              controller: scroll,
                              padding: const EdgeInsets.all(20),
                              children: [
                                Text(
                                  graded ? '선택지와 해설' : '답안 선택',
                                  style: const TextStyle(
                                    color: pine,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ...responses,
                                const SizedBox(height: 24),
                              ],
                            ),
                          )
                        : ListView(
                            controller: scroll,
                            padding: const EdgeInsets.all(20),
                            children: [...prompt, ...responses, ...sources],
                          ),
                  ),
                ),
              ),
      );
    },
  );
}
