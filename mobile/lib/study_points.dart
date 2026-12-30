part of 'study.dart';

final _pointCache = Expando<Map<String, Set<String>>>();

/// One point per question per day, however often it is answered correctly.
/// Old records count, and merging, syncing or restoring a backup never adds a
/// question twice. See [pointDays].
extension StudyPoints on StudyController {
  // A change always publishes a new state, so its points can be kept.
  Map<String, Set<String>> get _pointDays =>
      _pointCache[state] ??= pointDays(state);

  int get points => _pointDays.values.fold(0, (sum, day) => sum + day.length);

  int pointsOn(String day) => _pointDays[day]?.length ?? 0;

  /// Points of the Monday-to-Sunday week that contains [date].
  int pointsInWeek(DateTime date) {
    // Calendar arithmetic, so a daylight saving change cannot move the day.
    final monday = date.day - (date.weekday - DateTime.monday);
    return [
      for (var i = 0; i < 7; i++)
        pointsOn(dayKey(DateTime(date.year, date.month, monday + i))),
    ].fold(0, (sum, n) => sum + n);
  }

  int pointsLastWeek(DateTime date) =>
      pointsInWeek(DateTime(date.year, date.month, date.day - 7));

  /// Whether this answer was the one that earned the question's daily point.
  bool earnedPoint(Map attempt) {
    if (attempt['correct'] != true) return false;
    final elsewhere = state['mobilePoints'][attempt['day']] as List?;
    if (elsewhere?.contains(pointCode(attempt['questionId'] as String)) ??
        false) {
      return false;
    }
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
