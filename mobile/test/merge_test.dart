import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';

import 'study_test.dart' show MemoryStorage;

Map<String, dynamic> attempt(String id, String day, {bool correct = true}) => {
  'id': id,
  'questionId': 'q1',
  'day': day,
  'answer': correct ? 1 : 0,
  'confidence': 'sure',
  'correct': correct,
  'at': DateTime.parse(day).millisecondsSinceEpoch,
};
Map<String, dynamic> records(List<Map<String, dynamic>> attempts) =>
    initialState()..['attempts'] = attempts;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuestionBank bank;
  setUpAll(() async {
    bank = await QuestionBank.loadAll();
  });
  test('overlapping guest and account attempts merge once and rebuild review schedule', () {
    final first = attempt('one', '2026-12-24');
    final local = records([first, attempt('two', '2026-12-25')]);
    final remote = records([
      first,
      attempt('three', '2026-12-26', correct: false),
    ]);
    final before = jsonEncode([local, remote]);
    final merged = mergeStudyRecords(local, remote);
    expect(merged['attempts'], hasLength(3));
    expect(merged['progress']['q1']['count'], 3);
    expect(merged['progress']['q1']['stage'], 0);
    expect(merged['progress']['q1']['due'], '2026-12-27');
    expect(merged['progress']['q1']['correct'], false);
    expect(jsonEncode([local, remote]), before);
    expect(mergeStudyRecords(merged, remote), merged);
  });
  test(
    'repeated legacy attempts keep multiplicity and stable IDs on re-import',
    () {
      final legacy = attempt('unused', '2026-12-25')..remove('id');
      final source = records([legacy, Map<String, dynamic>.from(legacy)]);
      final merged = mergeStudyRecords(source, source);
      expect(merged['attempts'], hasLength(2));
      expect(
        (merged['attempts'] as List).map((a) => a['id']).toSet(),
        hasLength(2),
      );
      expect(mergeStudyRecords(merged, source)['attempts'], merged['attempts']);
    },
  );
  test('bookmark deletions and newer settings beat old backups', () {
    final local = initialState();
    final remote = initialState();
    local['bookmarks'] = ['new'];
    remote['bookmarks'] = ['deleted', 'old'];
    local['edits'] = {'star:deleted': 200, 'setting:dailyGoal': 300};
    remote['edits'] = {'star:deleted': 100, 'setting:dailyGoal': 200};
    local['settings']['dailyGoal'] = 20;
    remote['settings']['dailyGoal'] = 30;
    final merged = mergeStudyRecords(local, remote);
    expect(merged['bookmarks'], ['new', 'old']);
    expect(merged['settings']['dailyGoal'], 20);
    expect(merged['edits']['star:deleted'], 200);
  });
  test('focus overlap is not double-counted; newer spaces and unknown fields survive', () {
    final local = initialState();
    final remote = initialState();
    local['focus'] = [
      [0, 100],
      [200, 300],
    ];
    remote['focus'] = [
      [50, 250],
    ];
    local['studySpaces'] = {
      'a': {'updatedAt': 20, 'value': 'new'},
    };
    remote['studySpaces'] = {
      'a': {'updatedAt': 10, 'value': 'old'},
      'b': {'updatedAt': 30},
    };
    local['localExtra'] = {'preserved': true};
    remote['remoteExtra'] = {'preserved': true};
    local['mobileBeforeMerge'] = initialState();
    remote['mobileBeforeRestore'] = initialState();
    final merged = mergeStudyRecords(local, remote);
    expect(merged['focus'], [
      [0, 300],
    ]);
    expect(merged['studySpaces']['a']['value'], 'new');
    expect(merged['studySpaces']['b']['updatedAt'], 30);
    expect(merged['localExtra']['preserved'], true);
    expect(merged['remoteExtra']['preserved'], true);
    expect(merged.containsKey('mobileBeforeMerge'), false);
    expect(merged.containsKey('mobileBeforeRestore'), false);
  });
  test('truncated history keeps summary counts and duplicate-ID conflicts stop safely', () {
    final local = records([attempt('one', '2026-12-24')]);
    local['progress'] = {
      'q1': {
        'stage': 3,
        'due': '2027-01-10',
        'correct': true,
        'count': 30,
        'lastStudied': '2026-12-27',
      },
    };
    final remote = records([attempt('two', '2026-12-25')]);
    final merged = mergeStudyRecords(local, remote);
    expect(merged['progress']['q1']['count'], 30);
    expect(merged['progress']['q1']['due'], '2027-01-10');
    expect(
      () => mergeStudyRecords(
        local,
        records([attempt('one', '2026-12-24', correct: false)]),
      ),
      throwsFormatException,
    );
  });
  test(
    'newer answers still update a summary with incomplete older history',
    () {
      final local = records([attempt('new', '2026-12-28', correct: false)]);
      final remote = initialState();
      remote['progress'] = {
        'q1': {
          'stage': 3,
          'due': '2027-01-10',
          'correct': true,
          'count': 30,
          'lastStudied': '2026-12-27',
        },
      };
      final merged = mergeStudyRecords(local, remote);
      expect(merged['progress']['q1']['count'], 31);
      expect(merged['progress']['q1']['correct'], false);
      expect(merged['progress']['q1']['due'], '2026-12-29');
    },
  );
  test('local checkpoint is retained for backup merge but excluded from account payload', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.start([bank.questions.first]);
    final session = copyRecords(c.state)['mobileSession'];
    final source = records([attempt('remote', '2026-12-25')]);
    await c.mergeBackup(jsonEncode(source));
    expect(c.state['mobileSession'], session);
    expect(c.state['mobileBeforeMerge']['attempts'], isEmpty);
    final plan = c.prepareAccountMerge(
      account: 'a' * 64,
      revision: 0,
      remoteState: null,
    );
    final request = plan.request(
      currentAccount: 'a' * 64,
      currentGuestId: c.guestId,
      currentStateJson: jsonEncode(c.state),
    );
    expect(request['state']['mobileSession'], null);
    expect(request['state']['session'], null);
    expect(request['state'].containsKey('mobileBeforeMerge'), false);
    expect(request['mutationId'], plan.mutationId);
    expect(request['deviceId'], c.guestId);
    expect(c.state['mobileSession'], session);
  });
  test(
    'failed merge leaves disk, guest identity and current records unchanged',
    () async {
      final storage = MemoryStorage();
      final c = await StudyController.load(storage, bank);
      await c.star(bank.questions.first.id);
      final before = jsonEncode(c.state);
      final disk = storage.value;
      final id = c.guestId;
      storage.fail = true;
      await expectLater(
        c.mergeBackup(jsonEncode(records([attempt('one', '2026-12-25')]))),
        throwsStateError,
      );
      expect(jsonEncode(c.state), before);
      expect(storage.value, disk);
      expect(c.guestId, id);
      expect(c.busy, false);
    },
  );
  test('account merge is only a preview and refuses changed account or changed learning data', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.change((s) => s['attempts'] = [attempt('guest', '2026-12-25')]);
    final before = jsonEncode(c.state);
    final plan = c.prepareAccountMerge(
      account: 'a' * 64,
      revision: 4,
      remoteState: records([attempt('remote', '2026-12-26')]),
    );
    expect(jsonEncode(c.state), before);
    Map<String, dynamic> request([String? account]) => plan.request(
      currentAccount: account ?? 'a' * 64,
      currentGuestId: c.guestId,
      currentStateJson: jsonEncode(c.state),
    );
    expect(request()['baseRevision'], 4);
    expect(request()['state']['attempts'], hasLength(2));
    expect(request(), request());
    expect(() => request('b' * 64), throwsStateError);
    await c.star(bank.questions.first.id);
    expect(() => request(), throwsStateError);
    expect(
      () => c.prepareAccountMerge(
        account: 'a' * 64,
        revision: 1,
        remoteState: null,
      ),
      throwsFormatException,
    );
  });
  test('backup merge can be undone without importing guest identity or nested recovery copies', () async {
    final c = await StudyController.load(MemoryStorage(), bank);
    await c.star(bank.questions.first.id);
    final original = c.export();
    await c.mergeBackup(jsonEncode(records([attempt('remote', '2026-12-25')])));
    expect(c.attempts, hasLength(1));
    expect(c.export(), isNot(contains('mobileBeforeMerge')));
    expect(c.export(), isNot(contains(c.guestId)));
    await c.restore(jsonEncode(c.state['mobileBeforeMerge']));
    expect(c.export(), original);
  });
}
