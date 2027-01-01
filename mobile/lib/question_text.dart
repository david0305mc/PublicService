part of 'main.dart';

String _failure(Object error, String fallback) =>
    error is QuestionTextException ? '문제 자료를 열지 못했습니다. 다시 시도해 주세요.' : fallback;

/// Reads the text of [questions] before showing [builder], and keeps it in
/// memory for as long as this screen exists.
class _QuestionTextGate extends StatefulWidget {
  const _QuestionTextGate({
    super.key,
    required this.bank,
    required this.questions,
    required this.title,
    required this.builder,
  });
  final QuestionBank bank;
  final List<Question> questions;
  final String title;
  final WidgetBuilder builder;
  @override
  State<_QuestionTextGate> createState() => _QuestionTextGateState();
}

class _QuestionTextGateState extends State<_QuestionTextGate> {
  // The caller may rebuild with a finished, empty session. Keep the first list.
  late final bank = widget.bank;
  late final questions = widget.questions;
  late bool ready = questions.every((q) => q.hasText);
  bool failed = false;

  @override
  void initState() {
    super.initState();
    bank.hold(questions);
    if (!ready) unawaited(read());
  }

  Future<void> read() async {
    try {
      await bank.ensureLoaded(questions);
      if (mounted) setState(() => ready = true);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    bank.release(questions);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ready
      ? widget.builder(context)
      : Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: Center(
            child: failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '문제 자료를 열지 못했습니다.\n저장된 학습 기록은 그대로입니다.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () {
                          setState(() => failed = false);
                          unawaited(read());
                        },
                        child: const Text('다시 시도'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        );
}

/// Full-text search for the question finder. Previews and units are matched
/// from the index at once; this adds matches found inside the question packs.
class _TextSearch extends ChangeNotifier {
  _TextSearch(this.bank);
  final QuestionBank bank;
  Set<String> matches = const {};
  bool searching = false, failed = false;
  int _run = 0;
  Timer? _delay;
  bool _disposed = false;

  void search(String query, List<Question> scope) {
    final run = ++_run;
    _delay?.cancel();
    matches = const {};
    failed = false;
    searching = query.isNotEmpty && scope.isNotEmpty;
    notifyListeners();
    if (!searching) return;
    // Wait for a pause in typing before reading packs.
    _delay = Timer(const Duration(milliseconds: 350), () async {
      Set<String>? found;
      try {
        found = await bank.searchText(
          query,
          scope,
          cancelled: () => _disposed || run != _run,
        );
      } catch (_) {
        if (_disposed || run != _run) return;
        failed = true;
      }
      if (_disposed || run != _run) return;
      matches = found ?? const {};
      searching = false;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _delay?.cancel();
    super.dispose();
  }
}
