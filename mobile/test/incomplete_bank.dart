import 'package:gongbu_mobile/study.dart';

/// The same bank with one question withheld, as when its review is pending.
/// Every real session is complete, so locked mocks are tested with this.
QuestionBank withhold(QuestionBank bank, String id) {
  assert(bank.byId.containsKey(id));
  return QuestionBank(
    bank.version,
    bank.subjects,
    [
      for (final q in bank.questions)
        if (q.id != id) q,
    ],
    tracks: bank.tracks,
    examRules: bank.examRules,
  );
}
