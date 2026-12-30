part of 'study.dart';

/// Points come from the stored attempts, so old records count and merging or
/// restoring a backup never adds them twice. Nothing extra is saved.
extension StudyPoints on StudyController {
  /// One point per question per day, however often it is answered correctly.
  int get points => _pointKeys(attempts).length;

  int pointsOn(String day) =>
      _pointKeys(attempts.where((a) => a['day'] == day)).length;

  /// Points of the Monday-to-Sunday week that contains [date].
  int pointsInWeek(DateTime date) {
    // Calendar arithmetic, so a daylight saving change cannot move the day.
    final monday = date.day - (date.weekday - DateTime.monday);
    final from = dayKey(DateTime(date.year, date.month, monday));
    final until = dayKey(DateTime(date.year, date.month, monday + 7));
    return _pointKeys(
      attempts.where((a) {
        final day = a['day'];
        return day is String &&
            day.compareTo(from) >= 0 &&
            day.compareTo(until) < 0;
      }),
    ).length;
  }

  int pointsLastWeek(DateTime date) =>
      pointsInWeek(DateTime(date.year, date.month, date.day - 7));

  /// Whether this answer was the one that earned the question's daily point.
  bool earnedPoint(Map attempt) {
    if (attempt['correct'] != true) return false;
    final first = attempts.firstWhere(
      (a) =>
          a['correct'] == true &&
          a['questionId'] == attempt['questionId'] &&
          a['day'] == attempt['day'],
      orElse: () => attempt,
    );
    return first['id'] == attempt['id'];
  }
}

Set<(Object?, Object?)> _pointKeys(Iterable<dynamic> attempts) => {
  for (final a in attempts)
    if (a['correct'] == true) (a['questionId'], a['day']),
};
