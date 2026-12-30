import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async => bank = await QuestionBank.loadAll());

  test('papers contain each official question exactly once and retain booklet boundaries', () {
    final ids = bank.papers
        .expand((p) => p.questions)
        .map((q) => q.id)
        .toList();
    expect(ids.length, bank.questions.where((q) => q.official).length);
    expect(ids.toSet().length, ids.length);
    for (final paper in bank.papers) {
      expect(
        paper.questions.every(
          (q) =>
              q.official &&
              q.subject == paper.subject &&
              q.data['examId'] == paper.first.data['examId'] &&
              q.data['booklet'] == paper.first.data['booklet'],
        ),
        isTrue,
      );
    }
    expect(bank.tracks.any((t) => t['id'] == 'civil-9'), isTrue);
  });

  test('my exam prioritizes actual civil papers including historical common subjects and persists', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.configureExam('civil-9', ['local']);
    expect(c.examTitle, '9급 일반토목');
    expect(c.myPapers, isNotEmpty);
    expect(
      c.myPapers.every(
        (p) =>
            p.source == 'local' &&
            {
              'korean',
              'english',
              'history',
              'mechanics',
              'civil',
            }.contains(p.subject),
      ),
      isTrue,
    );
    expect(c.myPapers.any((p) => p.subject == 'history'), isTrue);
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.examConfigured, isTrue);
    expect(reopened.myPapers.map((p) => p.id), c.myPapers.map((p) => p.id));
    await expectLater(c.configureExam('civil-9', []), throwsFormatException);
  });

  test('two paper checkpoints survive switching, restarting the app, review and changing my exam', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    final a = bank.papers.firstWhere(
      (p) => p.subject == 'mechanics' && p.source == 'national',
    );
    final b = bank.papers.firstWhere(
      (p) => p.subject == 'civil' && p.source == 'local',
    );
    await c.openPaper(a);
    await c.answer(a.first, a.first.key.first, 'sure');
    await c.next();
    await c.openPaper(b);
    await c.answer(b.first, b.first.key.first, 'unsure');
    final reopened = await StudyController.load(storage, bank);
    expect(reopened.paperCheckpoint(a)!['index'], 1);
    expect(reopened.paperCheckpoint(b)!['answers'][b.first.id], isNotNull);
    await reopened.start([a.first], mode: 'review', label: '오늘 복습');
    await reopened.configureExam('hann-advanced', ['hann']);
    await reopened.openPaper(a);
    expect(reopened.session!['index'], 1);
    expect(reopened.savedPapers.map((p) => p.id), containsAll([a.id, b.id]));
    expect(reopened.attempts, hasLength(2));
    expect(reopened.paperStatus(a), '풀이 중');
  });

  test(
    'shelf removal and a fresh paper attempt preserve answer history',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final p = bank.papers.first;
      await c.openPaper(p);
      await c.answer(p.first, p.first.key.first, 'sure');
      await c.savePaper(p, false);
      expect(c.savedPapers, isEmpty);
      expect(c.attempts, hasLength(1));
      await c.openPaper(p, restart: true);
      expect(c.session!['answers'], isEmpty);
      expect(c.attempts, hasLength(1));
      await c.answer(p.first, p.first.key.first, 'sure');
      expect(c.attempts, hasLength(2));
    },
  );

  test('a failed paper switch commits neither shelf membership nor the new checkpoint', () async {
    final storage = MemoryStorage();
    final c = await StudyController.load(storage, bank);
    await c.openPaper(bank.papers.first);
    final before = c.export();
    storage.fail = true;
    await expectLater(c.openPaper(bank.papers.last), throwsStateError);
    expect(c.export(), before);
  });

  test('legacy backups gain empty shelf state and malformed checkpoint imports are rejected', () async {
    final state = initialState()
      ..remove('mobileLibrary')
      ..remove('mobilePaperSessions');
    state['unknownWebField'] = {'preserved': true};
    final parsed = parseState(jsonEncode(state));
    expect(parsed['mobileLibrary'], isEmpty);
    expect(parsed['unknownWebField'], state['unknownWebField']);
    parsed['mobilePaperSessions'] = {
      'bad': {
        'paperId': 'bad',
        'ids': [],
        'index': 0,
        'revisions': {},
        'answers': {},
      },
    };
    expect(() => parseState(jsonEncode(parsed)), throwsFormatException);
  });

  test(
    'paper checkpoints with a changed key revision cannot silently resume',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      final paper = bank.papers.first;
      await c.openPaper(paper);
      await c.answer(paper.first, paper.first.key.first, 'sure');
      await c.change((s) {
        s['mobilePaperSessions'][paper.id]['revisions'][paper.first.id] =
            paper.first.revision + 1;
      });
      expect(c.paperCheckpoint(paper), isNull);
      await c.start([bank.questions.first]);
      // start archives the still-valid active checkpoint; corrupt that archived
      // copy to model a later content update while this paper was inactive.
      await c.change((s) {
        s['mobilePaperSessions'][paper.id]['revisions'][paper.first.id] =
            paper.first.revision + 1;
      });
      await c.openPaper(paper);
      expect(c.session!['answers'], isEmpty);
      expect(c.attempts, hasLength(1));
    },
  );

  test('backup merge combines shelf edits without resurrecting removals and keeps local checkpoints', () async {
    final local = await StudyController.load(MemoryStorage(), bank);
    final remote = await StudyController.load(MemoryStorage(), bank);
    final paper = bank.papers.first;
    await local.openPaper(paper);
    await local.next();
    await remote.savePaper(paper, true);
    await local.change((s) {
      s['mobileLibrary'][paper.id] = {'saved': false, 'updatedAt': 200};
    });
    await remote.change((s) {
      s['mobileLibrary'][paper.id]['updatedAt'] = 100;
    });
    final merged = mergeStudyRecords(local.state, remote.state);
    expect(merged['mobileLibrary'][paper.id]['saved'], isFalse);
    expect(merged['mobilePaperSessions'][paper.id]['index'], 1);
    expect(syncItems(merged), isNot(contains('paper:${paper.id}')));
  });

  test(
    'review estimates use sufficient measured foreground times and due order',
    () async {
      final c = await StudyController.load(MemoryStorage(), bank);
      expect(c.reviewMinutes(10), isNull);
      final questions = bank.questions
          .where((q) => q.key.isNotEmpty)
          .take(3)
          .toList();
      for (var i = 0; i < questions.length; i++) {
        final q = questions[i];
        await c.start([q]);
        await c.answer(
          q,
          q.key.first,
          'sure',
          now: DateTime(2026, 12, 20 + i),
          elapsedMs: [30000, 60000, 90000][i],
        );
      }
      expect(c.reviewMinutes(10), 10);
      expect(
        c.dueQuestions(now: DateTime(2026, 12, 26)).take(3).map((q) => q.id),
        questions.map((q) => q.id),
      );
    },
  );

  test(
    'backup creation date stays on this device and survives import and restart',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      final at = DateTime(2026, 12, 26, 18);
      await c.markBackupCreated(now: at);
      expect(c.lastBackupAt, at.millisecondsSinceEpoch);
      expect(c.export(), isNot(contains('lastBackupAt')));
      await c.restore(jsonEncode(initialState()));
      expect(
        (await StudyController.load(storage, bank)).lastBackupAt,
        at.millisecondsSinceEpoch,
      );
    },
  );
}
