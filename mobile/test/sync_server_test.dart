import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/study.dart';
import 'package:gongbu_mobile/sync_api.dart';
import 'package:gongbu_mobile/sync_service.dart';

import 'study_test.dart' show MemoryStorage;
import 'sync_fake.dart' show MemorySessions;

// Runs the app's client against the real server code from backend/src, so the
// two sets of rules cannot drift apart. Needs `npm ci` in backend/.
void main() {
  final external = Platform.environment['SYNC_TEST_URL'];
  final skip =
      external == null &&
          !Directory('../backend/node_modules/jose').existsSync()
      ? 'backend packages are not installed'
      : null;
  Process? process;
  late HttpSyncApi api;
  final bank = QuestionBank('test', const [], const []);
  setUpAll(() async {
    if (skip != null) return;
    if (external == null) {
      process = await Process.start('node', [
        '../backend/tests/local-server.mjs',
      ]);
      final port = await process!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 20));
      api = HttpSyncApi(Uri.parse('http://127.0.0.1:$port'));
    } else {
      api = HttpSyncApi(Uri.parse(external));
    }
  });
  tearDownAll(() => process?.stdin.close());

  test(
    'old API receives no session header or learning data on version check',
    () async {
      final old = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => old.close(force: true));
      final seen = <String>[];
      old.listen((request) async {
        seen.add(request.uri.path);
        expect(request.headers.value(HttpHeaders.authorizationHeader), isNull);
        request.response.write('{"sync":{"schemaVersion":2}}');
        await request.response.close();
      });
      final client = HttpSyncApi(Uri.parse('http://127.0.0.1:${old.port}'));
      await expectLater(
        client.sync(
          'session',
          cursor: 0,
          generation: null,
          items: const [SyncItem('pin:p', true, 1)],
        ),
        throwsA(isA<SyncException>()),
      );
      expect(seen, ['/v1/config']);
    },
  );

  final run = DateTime.now().microsecondsSinceEpoch;
  Future<(StudyController, SyncService)> phone() async {
    final c = await StudyController.load(MemoryStorage(), bank);
    final sync = SyncService(api: api, sessions: MemorySessions());
    addTearDown(sync.dispose);
    await sync.attach(c);
    return (c, sync);
  }

  test(
    'every kind of record passes the real server and arrives unchanged',
    () async {
      final (a, first) = await phone();
      final (b, second) = await phone();
      await a.change((s) {
        for (var i = 0; i < 1300; i++) {
          s['progress']['official-2026-national-law-$i'] = {
            'stage': i % 5,
            'due': '2027-01-0${i % 9 + 1}',
            'correct': i.isEven,
            'confidence': ['sure', 'unsure', 'unknown'][i % 3],
            'count': i,
            'wrongCount': i ~/ 2,
            'lastStudied': '2026-12-30',
          };
        }
        // Older records can lack these two fields.
        s['progress']['old'] = {
          'stage': 0,
          'due': '2026-12-01',
          'correct': false,
          'count': 1,
        };
        s['bookmarks'] = ['q1', 'q2'];
        s['mobileLibrary']['national-9-2026::law::%EA%B0%80'] = {
          'saved': true,
          'pinned': true,
          'updatedAt': 5,
        };
        s['mobileResume']['paper'] = {'i': 3, 'h': 'abcdefgh'};
        s['mobileDays']['2026-12-30:abcdefgh'] = {'n': 3, 'c': 2, 'u': 2};
        s['settings'].addAll({
          'trackId': 'tax-9',
          'dailyGoal': 30,
          'targetScore': 92.5,
          'targetDate': '2027-04-03',
          'historyCertified': true,
          'mobileExamConfigured': true,
          'mobileExamSources': ['national', 'local'],
        });
        s['mobileMockSummaries']['m1'] = {
          'title': '제77회 심화 모의고사',
          'profile': 'hann-advanced',
          'paperId': 'hann::77',
          'finishedAt': 1767060000000,
          'score': 80.0,
          'thresholdMet': true,
          'expired': false,
          'usedMs': 3600000,
          'subjects': {
            'history': {'score': 80.0, 'total': 50, 'correct': 40},
          },
        };
      });
      expect(
        await first.connect('learner-$run'),
        isTrue,
        reason: '${first.problem}',
      );
      expect(await first.mergeGuest(), isTrue, reason: '${first.problem}');
      expect(first.pending, 0);
      expect(await second.connect('learner-$run'), isTrue);
      expect(sameSyncValue(syncItems(b.state), syncItems(a.state)), isTrue);
      expect(b.progress, hasLength(1301));

      await b.star('q1');
      await second.sync();
      await first.sync();
      expect(a.bookmarks, ['q2']);

      final (c, other) = await phone();
      await other.connect('someone-$run');
      expect(c.progress, isEmpty);

      await first.deleteAccount(keepRecords: false);
      expect(a.progress, isEmpty);
      expect(await second.sync(), isFalse);
      expect(second.status, SyncStatus.needsLogin);
      expect(await second.connect('learner-$run'), isTrue);
      expect(await first.connect('learner-$run'), isTrue);
      expect(a.progress, hasLength(1301));
    },
    skip: skip,
  );

  test(
    'a refused login and a closed port are reported, not thrown away',
    () async {
      final (_, sync) = await phone();
      await expectLater(
        HttpSyncApi(Uri.parse('http://127.0.0.1:1')).openSession('x'),
        throwsA(
          isA<SyncException>().having(
            (e) => e.problem,
            'problem',
            SyncProblem.network,
          ),
        ),
      );
      await expectLater(
        api.sync('gs_wrong', cursor: 0, generation: null, items: const []),
        throwsA(
          isA<SyncException>().having(
            (e) => e.problem,
            'problem',
            SyncProblem.login,
          ),
        ),
      );
      expect(sync.connected, isFalse);
    },
    skip: skip,
  );
}
