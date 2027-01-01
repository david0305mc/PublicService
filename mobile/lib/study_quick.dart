part of 'study.dart';

const quickCount = 10;

/// The home button that starts a short mixed set without choosing a paper.
extension QuickStudy on StudyController {
  /// Real past questions of my exam that can be graded and whose explanation
  /// is finished.
  List<Question> get quickPool => bank.questions
      .where(
        (q) =>
            q.official &&
            !q.autoCredit &&
            q.key.isNotEmpty &&
            q.data['voided'] != true &&
            q.data['partialReview'] != true &&
            matchesMyExam(q) &&
            !(q.subject == 'history' &&
                skipsHistory &&
                examCategory == ExamCategory.civil),
      )
      .toList();

  /// Unseen questions first, then the ones studied longest ago. Subjects take
  /// turns, and a recent year is a little more likely than an old one.
  List<Question> pickQuick({String? subject, Random? random}) {
    final dice = random ?? Random();
    final newest = <String, int>{};
    final pool = quickPool
        .where((q) => subject == null || q.subject == subject)
        .toList();
    for (final q in pool) {
      newest[q.subject] = max(newest[q.subject] ?? 0, q.year);
    }
    // Weighted order without repeats: the smallest draw comes first.
    final draw = {
      for (final q in pool)
        q.id:
            -log(1 - dice.nextDouble()) *
            (1 + (newest[q.subject]! - q.year) / 5),
    };
    String seen(Question q) => progress[q.id]?['lastStudied'] as String? ?? '';
    pool.sort((a, b) {
      final day = seen(a).compareTo(seen(b));
      return day != 0 ? day : draw[a.id]!.compareTo(draw[b.id]!);
    });
    final bySubject = <String, List<Question>>{};
    for (final q in pool) {
      (bySubject[q.subject] ??= []).add(q);
    }
    final subjects = bySubject.keys.toList()..shuffle(dice);
    final result = <Question>[];
    for (var turn = 0; result.length < min(quickCount, pool.length); turn++) {
      for (final id in subjects) {
        final list = bySubject[id]!;
        if (turn < list.length && result.length < quickCount) {
          result.add(list[turn]);
        }
      }
    }
    return result;
  }
}
