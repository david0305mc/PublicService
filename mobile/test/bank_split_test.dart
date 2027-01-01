import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;
import 'unsplit_bank.dart';

class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.files);
  final Map<String, dynamic> files;
  @override
  Future<ByteData> load(String key) async {
    final value = files[key.replaceFirst('assets/bank/', '')];
    if (value == null) throw StateError('missing $key');
    return ByteData.sublistView(utf8.encode(jsonEncode(value)));
  }
}

Map<String, dynamic> _files() => {
  'index.json': {
    'schemaVersion': 2,
    'contentVersion': 'mobile-test',
    'subjects': [
      {'id': 'korean', 'name': '국어'},
    ],
    'order': [
      [0, 1],
      [1, 1],
      [0, 1],
    ],
    'papers': [
      {
        'examId': 'a',
        'examType': 'national',
        'subjectId': 'korean',
        'kind': 'official',
        'questions': [
          {'id': 'a1', 'answer': 0, 'partialReview': 'paper'},
          {'id': 'a2', 'answer': 1, 'gradingRevision': 3},
        ],
      },
      {
        'subjectId': 'korean',
        'kind': 'sample',
        'questions': [
          {'id': 's1', 'answer': 0},
        ],
      },
    ],
  },
  'packs/national/korean.json': {
    'schemaVersion': 2,
    'contentVersion': 'mobile-test',
    'questions': {
      'a1': {'bodyHtml': '첫째'},
      'a2': {'bodyHtml': '둘째'},
    },
  },
  'packs/sample/korean.json': {
    'schemaVersion': 2,
    'contentVersion': 'mobile-test',
    'questions': {
      's1': {'bodyHtml': '예제'},
    },
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('real content', () {
    late QuestionBank bank, before;
    setUpAll(() async {
      bank = await QuestionBank.loadAll();
      // The unsplit bank, with the two derived flags computed from its sources.
      before = QuestionBank(
        unsplitBank['contentVersion'] as String,
        (unsplitBank['subjects'] as List).cast<Map<String, dynamic>>(),
        [
          for (final q in unsplitBank['questions'] as List)
            Question({
              ...q as Map<String, dynamic>,
              'structured': q['content'] != null,
              'partialReview': q['keysComplete'] == true
                  ? null
                  : _pending(q['verification'] as Map?),
            }),
        ],
        tracks: (unsplitBank['tracks'] as List).cast<Map<String, dynamic>>(),
        examRules: unsplitBank['examRules'] as Map<String, dynamic>,
      );
    });

    test('questions keep their order, grading and rendered text', () {
      expect(bank.version, before.version);
      expect(bank.subjects, before.subjects);
      expect(bank.tracks, before.tracks);
      expect(bank.examRules, before.examRules);
      expect(bank.questions.length, before.questions.length);
      for (var i = 0; i < before.questions.length; i++) {
        final a = before.questions[i], b = bank.questions[i];
        expect(b.id, a.id);
        expect(b.key, a.key, reason: a.id);
        expect(b.revision, a.revision, reason: a.id);
        expect(b.label, a.label, reason: a.id);
        expect(b.options, a.options, reason: a.id);
        expect(b.presentation.stem, a.presentation.stem, reason: a.id);
        expect(b.presentation.choices, a.presentation.choices, reason: a.id);
        // The preview is new and partialReview is derived above.
        for (final field in b.data.keys) {
          if (field != 'preview' && field != 'partialReview') {
            expect(b.data[field], a.data[field], reason: '${a.id} $field');
          }
        }
      }
    });

    test('papers and timed mocks keep their IDs, questions and status', () {
      List<Object?> papers(QuestionBank value) => [
        for (final p in value.papers)
          [
            p.id,
            p.title,
            p.program,
            p.source,
            p.booklet,
            p.coverageLabel,
            p.questions.map((q) => q.id).toList(),
          ],
      ];
      List<Object?> mocks(QuestionBank value) => [
        for (final m in buildTimedExams(value))
          [
            m.id,
            m.title,
            m.minutes,
            m.expected,
            m.available,
            m.questions.map((q) => q.id).toList(),
          ],
      ];
      expect(bank.papers.any((p) => p.partiallyReviewed), isTrue);
      expect(papers(bank), papers(before));
      expect(mocks(bank), isNotEmpty);
      expect(mocks(bank), mocks(before));
    });

    test('records saved with the unsplit bank resume and grade', () async {
      final storage = MemoryStorage();
      final old = await StudyController.load(storage, before);
      final paper = before.papers.firstWhere((p) => p.questions.length >= 20);
      await old.openPaper(paper);
      await old.answer(paper.first, paper.first.key.first, 'sure');
      await old.next();
      await old.star(paper.first.id);
      final mock = buildTimedExams(before).firstWhere((m) => m.available);
      final start = DateTime.now().subtract(const Duration(days: 1));
      await old.startMock(mock, now: start);

      // The expired mock is graded while the new version starts.
      final c = await StudyController.load(storage, bank);
      expect(c.activeMock, isNull);
      expect(c.mockHistory.single['paperId'], mock.id);
      expect(c.canResume, isTrue);
      expect(c.session!['index'], 1);
      expect(c.bookmarks, [paper.first.id]);
      expect(c.progress[paper.first.id]['correct'], isTrue);
      expect(c.paperCheckpoint(bank.paperById[paper.id]!), isNotNull);
    });
  });

  test('interleaved papers, defaults and review flags are restored', () async {
    final bank = await QuestionBank.loadAll(bundle: _FakeBundle(_files()));
    expect(bank.questions.map((q) => q.id), ['a1', 's1', 'a2']);
    expect(bank.questions.map((q) => q.revision), [1, 1, 3]);
    expect(bank.questions.map((q) => q.body), ['첫째', '예제', '둘째']);
    expect(bank.byId['a1']!.reviewPending, isTrue);
    expect(bank.byId['a1']!.subjectReviewPending, isFalse);
  });

  test('damaged or mismatched files are refused', () async {
    final damages = <void Function(Map<String, dynamic>)>[
      (f) => f['index.json']['schemaVersion'] = 1,
      (f) => (f['index.json']['order'] as List).removeLast(),
      (f) => f['index.json']['papers'][1]['questions'][0]['id'] = 'a1',
      (f) => f['packs/national/korean.json']['contentVersion'] = 'old',
      (f) => f['packs/national/korean.json']['questions'].remove('a1'),
      (f) {
        final questions = f['packs/national/korean.json']['questions'] as Map;
        questions['other'] = questions.remove('a1');
      },
    ];
    for (final damage in damages) {
      final files = _files();
      damage(files);
      await expectLater(
        QuestionBank.loadAll(bundle: _FakeBundle(files)),
        throwsA(anyOf(isFormatException, isA<QuestionTextException>())),
      );
    }
  });
}

String? _pending(Map? verification) {
  const pending = 'partial-review-pending';
  if (verification?['subjectReviewStatus'] == pending) return 'subject';
  return verification?['subjectReviewStatus'] == null &&
          verification?['paperReviewStatus'] == pending
      ? 'paper'
      : null;
}
