import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.load());

  Future<StudyController> open([Map<String, dynamic>? settings]) async {
    final storage = MemoryStorage();
    if (settings != null) {
      final state = initialState();
      state['settings'] = {...state['settings'] as Map, ...settings};
      storage.value = jsonEncode(state);
    }
    return StudyController.load(storage, bank);
  }

  List<String> recentIds(StudyController c) =>
      c.recentExams.map((e) => e.trackId).toList();

  test('every exam and question belongs to a known category', () {
    for (final track in bank.tracks) {
      expect(examCategoryOf(track), isNotNull, reason: '${track['id']}');
    }
    for (final q in bank.questions) {
      expect(examCategoryOf(q.data), isNotNull, reason: q.id);
    }
    expect(examCategoryOf({'programId': 'new-program'}), isNull);
  });

  test('every exam has papers and its category contains all of them', () async {
    final c = await open();
    for (final track in bank.tracks) {
      await c.configureExam(track['id'] as String, examSourcesOf(track));
      expect(c.examCategory, examCategoryOf(track));
      expect(c.myPapers, isNotEmpty, reason: '${track['id']}');
      expect(
        c.myPapers.every((p) => c.inExamScope(p.first, ExamScope.category)),
        isTrue,
        reason: '${track['id']}',
      );
    }
  });

  test('scopes widen from my exam to its category to everything', () async {
    final c = await open();
    int count(ExamScope scope) =>
        bank.questions.where((q) => c.inExamScope(q, scope)).length;
    expect(count(ExamScope.mine), bank.questions.length);
    expect(count(ExamScope.category), bank.questions.length);
    await c.configureExam('realtor-stage1', ['realtor-stage1']);
    expect(count(ExamScope.mine), lessThan(count(ExamScope.category)));
    expect(count(ExamScope.category), lessThan(count(ExamScope.all)));
    expect(count(ExamScope.all), bank.questions.length);
    final programs = bank.papers
        .where((p) => c.inExamScope(p.first, ExamScope.category))
        .map((p) => p.program)
        .toSet();
    expect(programs, {'hann', 'realtor', 'driving', 'industrial-safety', 'electrical-engineer', 'electrical-craftsman'});
  });

  test('driving practice loads one-answer items in the certificate scope', () async {
    final c = await open();
    await c.configureExam('driving-ko', ['driving']);
    expect(c.examCategory, ExamCategory.certificate);
    final paper = c.myPapers.single;
    expect(paper.program, 'driving');
    expect(paper.partiallyReviewed, isTrue);
    final items = paper.questions;
    await bank.ensureLoaded(items);
    expect(items.first.id, 'driving-ko-20261130-0001');
    expect(items.first.key, [1]);
    expect(items.first.body, contains('모바일운전면허증'));
    for (final q in items) {
      expect(q.options.length, 4);
      expect(q.choiceNotes.length, 4);
      expect(q.key.length, 1);
      expect(q.revision, 1);
      expect(q.data['number'], isNot(anyOf(8, 15, 18, 29, 738)));
    }
    expect(buildTimedExams(bank).any((e) => e.profile == 'driving-ko'), isFalse);
  });

  test('recent exams are newest first, unique and limited', () async {
    final c = await open();
    expect(c.recentExams, isEmpty);
    await c.configureExam('civil-9', ['local']);
    await c.configureExam('hann-advanced', ['hann']);
    await c.configureExam('civil-9', ['national']);
    expect(recentIds(c), ['civil-9', 'hann-advanced']);
    expect(c.recentExams.first.sources, ['national']);
    for (final id in ['admin-7', 'finance-7', 'tax-7']) {
      await c.configureExam(id, ['national7']);
    }
    expect(recentIds(c), ['tax-7', 'finance-7', 'admin-7', 'civil-9']);
    expect(c.state['edits']['setting:mobileExamRecent'], isPositive);
  });

  test('an exam chosen before this version is kept as a recent exam', () async {
    final c = await open({
      'trackId': 'civil-9',
      'mobileExamSources': ['local'],
      'mobileExamConfigured': true,
    });
    expect(recentIds(c), ['civil-9']);
    await c.configureExam('hann-advanced', ['hann']);
    expect(recentIds(c), ['hann-advanced', 'civil-9']);
    expect(c.recentExams.last.sources, ['local']);
  });

  test('malformed and unknown recent exams never block a backup', () async {
    for (final broken in [
      'text',
      {'trackId': 'civil-9'},
      [
        null,
        3,
        {'trackId': 7, 'sources': <String>[]},
        {'trackId': 'admin-7'},
        {
          'trackId': 'admin-7',
          'sources': [1],
        },
      ],
    ]) {
      final c = await open({'mobileExamRecent': broken});
      expect(c.recentExams, isEmpty);
      await c.configureExam('civil-9', ['local']);
      expect(recentIds(c), ['civil-9']);
    }
    final c = await open({
      'mobileExamRecent': [
        {
          'trackId': 'future-exam',
          'sources': ['future'],
        },
        {
          'trackId': 'admin-7',
          'sources': ['retired'],
        },
      ],
    });
    expect(recentIds(c), ['admin-7']);
    expect(c.recentExams.single.sources, ['national7']);
    await c.configureExam('civil-9', ['local']);
    expect(
      (c.state['settings']['mobileExamRecent'] as List).map(
        (e) => e['trackId'],
      ),
      ['civil-9', 'future-exam', 'admin-7'],
    );
  });

  test('a saved exam this app does not have shows everything', () async {
    final c = await open({
      'trackId': 'future-exam',
      'mobileExamSources': ['future'],
      'mobileExamConfigured': true,
    });
    expect(c.examCategory, isNull);
    expect(c.recentExams, isEmpty);
    for (final scope in ExamScope.values) {
      expect(bank.questions.every((q) => c.inExamScope(q, scope)), isTrue);
    }
    expect(c.state['settings']['trackId'], 'future-exam');
  });

  test('backup and merge keep the newest recent exams', () async {
    final a = await open();
    final b = await open();
    await a.configureExam('civil-9', ['local']);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.configureExam('admin-7', ['national7']);
    await b.configureExam('hann-advanced', ['hann']);
    final restored = parseState(b.export());
    expect(
      restored['settings']['mobileExamRecent'],
      b.state['settings']['mobileExamRecent'],
    );
    for (final merged in [
      mergeStudyRecords(a.state, b.state),
      mergeStudyRecords(b.state, a.state),
    ]) {
      expect(merged['settings']['trackId'], 'hann-advanced');
      expect(
        merged['settings']['mobileExamRecent'],
        b.state['settings']['mobileExamRecent'],
      );
    }
  });
}
