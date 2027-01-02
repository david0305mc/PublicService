import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gongbu_mobile/app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

Map<String, dynamic> releaseJson({String tag = 'android-v0.3.4-7-build40'}) => {
  'tag_name': tag,
  'html_url': 'https://github.com/david0305mc/PublicService/releases/tag/$tag',
  'draft': false,
  'prerelease': false,
  'published_at': '2026-12-30T08:00:00Z',
  'assets': [
    {
      'name': 'smart-gichul.apk',
      'state': 'uploaded',
      'size': 124455403,
      'digest': 'sha256:${'a' * 64}',
      'browser_download_url':
          'https://github.com/david0305mc/PublicService/releases/download/$tag/smart-gichul.apk',
    },
  ],
};

class FakeAppUpdates implements AppUpdateGateway {
  @override
  bool supported = true;
  InstalledApp current = const InstalledApp('0.3.3', 6);
  AppRelease release = const AppRelease('0.3.4', 7);
  int requests = 0;
  int installedRequests = 0;
  Object? failure;
  Completer<AppRelease>? pending;
  @override
  Future<InstalledApp> installedApp() async {
    installedRequests++;
    return current;
  }

  @override
  Future<AppRelease> latestRelease() async {
    requests++;
    if (failure != null) throw failure!;
    return pending?.future ?? release;
  }
}

class _Headers implements HttpHeaders {
  final values = <String, Object>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.bytes, {this.statusCode = 200, int? length})
    : contentLength = length ?? bytes.length;
  final List<int> bytes;
  @override
  final int statusCode;
  @override
  final int contentLength;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.value(bytes).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.response);
  final _Response response;
  @override
  bool followRedirects = true;
  @override
  final _Headers headers = _Headers();
  @override
  Future<HttpClientResponse> close() async => response;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements HttpClient {
  _Client(_Response response) : request = _Request(response);
  final _Request request;
  Uri? requested;
  bool closed = false;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requested = url;
    return request;
  }

  @override
  void close({bool force = false}) {
    closed = force;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'reads installed version code and installer from runtime package metadata',
    () async {
      PackageInfo.setMockInitialValues(
        appName: '스마트 기출',
        packageName: 'app.david.smartstudy',
        version: '0.3.3',
        buildNumber: '6',
        buildSignature: '',
        installerStore: 'com.android.vending',
      );
      final installed = await GitHubAppUpdateGateway().installedApp();
      expect(installed.label, '0.3.3+6');
      expect(installed.fromPlayStore, isTrue);
      PackageInfo.setMockInitialValues(
        appName: '다른 앱',
        packageName: 'example.other',
        version: '0.3.3',
        buildNumber: '6',
        buildSignature: '',
      );
      await expectLater(
        GitHubAppUpdateGateway().installedApp(),
        throwsFormatException,
      );
    },
  );

  test(
    'parses published workflow APK including current release tag format',
    () {
      final release = AppRelease.parse(
        releaseJson(tag: 'android-v0.3.2-5-build39'),
      );
      expect(release.label, '0.3.2+5');
    },
  );

  test(
    'rejects drafts, prereleases, missing dates, unrelated releases and assets',
    () {
      final mutations = <void Function(Map<String, dynamic>)>[
        (j) => j['draft'] = true,
        (j) => j['prerelease'] = true,
        (j) => j['published_at'] = null,
        (j) => j['tag_name'] = 'v0.3.4',
        (j) => j['tag_name'] = 'android-v0.3.4-0-build40',
        (j) => j['html_url'] = 'https://example.com/release',
        (j) => j['assets'] = [],
        (j) => j['assets'].add(j['assets'][0]),
        (j) => j['assets'][0]['browser_download_url'] =
            'https://example.com/app.apk',
        (j) => j['assets'][0]['state'] = 'new',
        (j) => j['assets'][0]['size'] = 0,
        (j) => j['assets'][0]['digest'] = 'sha256:invalid',
      ];
      for (final mutate in mutations) {
        final json = releaseJson();
        mutate(json);
        expect(() => AppRelease.parse(json), throwsFormatException);
      }
    },
  );

  test(
    'fetches only fixed public API without credentials and closes client',
    () async {
      final client = _Client(_Response(utf8.encode(jsonEncode(releaseJson()))));
      final release = await HttpOverrides.runZoned(
        () => GitHubAppUpdateGateway().latestRelease(),
        createHttpClient: (_) => client,
      );
      expect(release.buildNumber, 7);
      expect(client.requested, latestAppReleaseUrl);
      expect(client.request.followRedirects, isFalse);
      expect(
        client.request.headers.values.keys,
        unorderedEquals(['accept', 'user-agent']),
      );
      expect(client.closed, isTrue);
    },
  );

  test(
    'HTTP errors, redirects, malformed and oversized responses fail closed',
    () async {
      for (final response in [
        _Response([], statusCode: 403),
        _Response([], statusCode: 302),
        _Response(utf8.encode('not-json')),
        _Response([], length: 262145),
        _Response(List.filled(262145, 32), length: -1),
      ]) {
        final client = _Client(response);
        await expectLater(
          HttpOverrides.runZoned(
            () => GitHubAppUpdateGateway().latestRelease(),
            createHttpClient: (_) => client,
          ),
          throwsA(anything),
        );
        expect(client.closed, isTrue);
      }
    },
  );

  test(
    'compares Android build numbers, never prompts an equal/older public APK',
    () async {
      final gateway = FakeAppUpdates();
      final updates = AppUpdateController(gateway: gateway);
      addTearDown(updates.dispose);
      for (final code in [5, 6, 7, 10]) {
        gateway.release = AppRelease('0.3.$code', code);
        await updates.check(force: true);
        expect(updates.showNotice, code > 6);
        expect(
          updates.status,
          code > 6 ? AppUpdateStatus.available : AppUpdateStatus.current,
        );
      }
      expect(gateway.installedRequests, 1);
    },
  );

  test('dismisses this version for session while settings and newer versions remain available', () async {
    final gateway = FakeAppUpdates();
    final updates = AppUpdateController(gateway: gateway);
    addTearDown(updates.dispose);
    await updates.check();
    updates.dismiss();
    expect(updates.showNotice, isFalse);
    expect(updates.status, AppUpdateStatus.available);
    await updates.check(force: true);
    expect(updates.showNotice, isFalse);
    gateway.release = const AppRelease('0.3.5', 8);
    await updates.check(force: true);
    expect(updates.showNotice, isTrue);
  });

  test('six-hour lifecycle throttle with manual recheck and concurrent request deduplication', () async {
    var now = DateTime.utc(2026, 12, 30);
    final gateway = FakeAppUpdates()..pending = Completer<AppRelease>();
    final updates = AppUpdateController(gateway: gateway, now: () => now);
    addTearDown(updates.dispose);
    final first = updates.check();
    final concurrent = updates.check(force: true);
    await Future<void>.delayed(Duration.zero);
    expect(gateway.requests, 1);
    gateway.pending!.complete(gateway.release);
    await Future.wait([first, concurrent]);
    await updates.check();
    expect(gateway.requests, 1);
    await updates.check(force: true);
    expect(gateway.requests, 2);
    now = now.add(const Duration(hours: 6));
    await updates.check();
    expect(gateway.requests, 3);
  });

  test('offline checking is silent and rate-limited; recovery preserves a known update', () async {
    final gateway = FakeAppUpdates()
      ..failure = const SocketException('offline');
    final updates = AppUpdateController(gateway: gateway);
    addTearDown(updates.dispose);
    await updates.check();
    expect(updates.status, AppUpdateStatus.unavailable);
    expect(updates.showNotice, isFalse);
    await updates.check();
    expect(gateway.requests, 1);
    gateway.failure = null;
    await updates.check(force: true);
    expect(updates.showNotice, isTrue);
    gateway.failure = const SocketException('offline');
    await updates.check(force: true);
    expect(updates.showNotice, isTrue);
  });

  test('unsupported platforms and Play installs do not compare against sideload APKs', () async {
    for (final play in [false, true]) {
      final gateway = FakeAppUpdates()
        ..supported = play
        ..current = const InstalledApp(
          '0.3.3',
          6,
          installerStore: 'com.android.vending',
        );
      final updates = AppUpdateController(gateway: gateway);
      await updates.check();
      expect(
        updates.status,
        play ? AppUpdateStatus.storeManaged : AppUpdateStatus.unsupported,
      );
      expect(gateway.requests, 0);
      expect(updates.showNotice, isFalse);
      updates.dispose();
    }
  });

  test('download opens fixed site; launch failure is recoverable', () async {
    final uris = <Uri>[];
    var succeeds = false;
    final updates = AppUpdateController(
      openUrl: (uri) async {
        uris.add(uri);
        if (!succeeds) throw const FormatException('cannot open');
        return true;
      },
    );
    addTearDown(updates.dispose);
    await updates.openDownloadPage();
    expect(updates.linkFailed, isTrue);
    succeeds = true;
    await updates.openDownloadPage();
    expect(updates.linkFailed, isFalse);
    await updates.openPlayStore();
    expect(uris, [
      Uri.parse(appDownloadPage),
      Uri.parse(appDownloadPage),
      appPlayStoreUrl,
    ]);
  });

  test(
    'completion after disposal does not notify or change release state',
    () async {
      final gateway = FakeAppUpdates()..pending = Completer<AppRelease>();
      final updates = AppUpdateController(gateway: gateway);
      var notifications = 0;
      updates.addListener(() => notifications++);
      final check = updates.check();
      await Future<void>.delayed(Duration.zero);
      updates.dispose();
      final before = notifications;
      gateway.pending!.complete(gateway.release);
      await check;
      expect(notifications, before);
      expect(updates.latest, isNull);
      await updates.check(force: true);
      expect(gateway.requests, 1);
    },
  );
}
