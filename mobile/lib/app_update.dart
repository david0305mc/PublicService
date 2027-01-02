import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const appDownloadPage =
    'https://gongbu-publicservice-david.wemadeconnec-5602.chatgpt.site/download';
const _repository = 'david0305mc/PublicService';
const _packageName = 'app.david.smartstudy';
final latestAppReleaseUrl = Uri.https(
  'api.github.com',
  '/repos/$_repository/releases/latest',
);
final appPlayStoreUrl = Uri.https('play.google.com', '/store/apps/details', {
  'id': _packageName,
});

class InstalledApp {
  const InstalledApp(this.version, this.buildNumber, {this.installerStore});
  final String version;
  final int buildNumber;
  final String? installerStore;
  bool get fromPlayStore => installerStore == 'com.android.vending';
  String get label => '$version+$buildNumber';
}

class AppRelease {
  const AppRelease(this.version, this.buildNumber);
  final String version;
  final int buildNumber;
  String get label => '$version+$buildNumber';

  /// Only the public APK produced by our release workflow is an update source.
  static AppRelease parse(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['draft'] != false ||
        value['prerelease'] != false ||
        value['published_at'] is! String ||
        DateTime.tryParse(value['published_at'] as String) == null) {
      throw const FormatException('공개 APK 릴리스가 아닙니다.');
    }
    final tag = value['tag_name'];
    final match = tag is String
        ? RegExp(r'^android-v(\d+\.\d+\.\d+)-(\d+)-build(\d+)$').firstMatch(tag)
        : null;
    if (match == null ||
        value['html_url'] !=
            'https://github.com/$_repository/releases/tag/$tag') {
      throw const FormatException('앱 릴리스 형식이 아닙니다.');
    }
    final code = int.tryParse(match.group(2)!);
    final assets = value['assets'];
    if (code == null || code <= 0 || assets is! List) {
      throw const FormatException('앱 버전 또는 APK가 없습니다.');
    }
    final apks = assets.whereType<Map<String, dynamic>>().where(
      (asset) => asset['name'] == 'smart-gichul.apk',
    );
    if (apks.length != 1) {
      throw const FormatException('공개 APK가 하나여야 합니다.');
    }
    final apk = apks.single;
    if (apk['state'] != 'uploaded' ||
        apk['size'] is! int ||
        (apk['size'] as int) <= 0 ||
        apk['digest'] is! String ||
        !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(apk['digest'] as String) ||
        apk['browser_download_url'] !=
            'https://github.com/$_repository/releases/download/$tag/smart-gichul.apk') {
      throw const FormatException('공개 APK 자산을 확인할 수 없습니다.');
    }
    return AppRelease(match.group(1)!, code);
  }
}

abstract class AppUpdateGateway {
  bool get supported;
  Future<InstalledApp> installedApp();
  Future<AppRelease> latestRelease();
}

class GitHubAppUpdateGateway implements AppUpdateGateway {
  @override
  bool get supported => Platform.isAndroid;

  @override
  Future<InstalledApp> installedApp() async {
    final info = await PackageInfo.fromPlatform();
    final code = int.tryParse(info.buildNumber);
    if (info.packageName != _packageName || code == null || code <= 0) {
      throw const FormatException('설치된 앱 버전을 확인할 수 없습니다.');
    }
    return InstalledApp(
      info.version,
      code,
      installerStore: info.installerStore,
    );
  }

  @override
  Future<AppRelease> latestRelease() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      return await _readRelease(client).timeout(const Duration(seconds: 8));
    } finally {
      client.close(force: true);
    }
  }

  Future<AppRelease> _readRelease(HttpClient client) async {
    final request = await client.getUrl(latestAppReleaseUrl);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.github+json',
    );
    request.headers.set(HttpHeaders.userAgentHeader, 'SmartGichul-UpdateCheck');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw const HttpException('최신 공개 버전을 확인할 수 없습니다.');
    }
    const limit = 256 * 1024;
    if (response.contentLength > limit) {
      throw const FormatException('릴리스 응답이 너무 큽니다.');
    }
    final bytes = <int>[];
    await for (final chunk in response) {
      if (bytes.length + chunk.length > limit) {
        throw const FormatException('릴리스 응답이 너무 큽니다.');
      }
      bytes.addAll(chunk);
    }
    return AppRelease.parse(jsonDecode(utf8.decode(bytes)));
  }
}

enum AppUpdateStatus {
  idle,
  checking,
  current,
  available,
  unavailable,
  unsupported,
  storeManaged,
}

class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    AppUpdateGateway? gateway,
    DateTime Function()? now,
    Future<bool> Function(Uri)? openUrl,
  }) : gateway = gateway ?? GitHubAppUpdateGateway(),
       _now = now ?? DateTime.now,
       _openUrl = openUrl ?? _launch;

  static Future<bool> _launch(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
  final AppUpdateGateway gateway;
  final DateTime Function() _now;
  final Future<bool> Function(Uri) _openUrl;
  InstalledApp? installed;
  AppRelease? latest;
  AppUpdateStatus status = AppUpdateStatus.idle;
  bool linkFailed = false;
  DateTime? _lastCheck;
  Future<void>? _checking;
  int? _dismissedBuild;
  bool _disposed = false;

  bool get showNotice =>
      latest != null &&
      installed != null &&
      !installed!.fromPlayStore &&
      latest!.buildNumber > installed!.buildNumber &&
      latest!.buildNumber != _dismissedBuild;

  Future<void> check({bool force = false}) {
    if (_disposed) return Future.value();
    if (_checking != null) return _checking!;
    final last = _lastCheck;
    if (!force &&
        last != null &&
        _now().difference(last) < const Duration(hours: 6)) {
      return Future.value();
    }
    _lastCheck = _now();
    final future = _check();
    _checking = future;
    return future.whenComplete(() => _checking = null);
  }

  Future<void> _check() async {
    if (!gateway.supported) {
      status = AppUpdateStatus.unsupported;
      _changed();
      return;
    }
    status = AppUpdateStatus.checking;
    _changed();
    try {
      installed ??= await gateway.installedApp().timeout(
        const Duration(seconds: 3),
      );
      if (_disposed) return;
      if (installed!.fromPlayStore) {
        status = AppUpdateStatus.storeManaged;
      } else {
        final release = await gateway.latestRelease();
        if (_disposed) return;
        latest = release;
        status = release.buildNumber > installed!.buildNumber
            ? AppUpdateStatus.available
            : AppUpdateStatus.current;
      }
    } catch (_) {
      // Offline, rate limiting and invalid metadata must never block study.
      // Keep a previously confirmed update available after a failed recheck.
      if (!_disposed) status = AppUpdateStatus.unavailable;
    }
    _changed();
  }

  void dismiss() {
    _dismissedBuild = latest?.buildNumber;
    _changed();
  }

  Future<void> openDownloadPage() => _open(Uri.parse(appDownloadPage));
  Future<void> openPlayStore() => _open(appPlayStoreUrl);
  Future<void> _open(Uri uri) async {
    try {
      linkFailed = !await _openUrl(uri);
    } catch (_) {
      linkFailed = true;
    }
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class AppUpdateScope extends InheritedNotifier<AppUpdateController> {
  const AppUpdateScope({
    super.key,
    required AppUpdateController controller,
    required super.child,
  }) : super(notifier: controller);
  static AppUpdateController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppUpdateScope>()?.notifier;
}

/// Outside the Navigator so an active question/annotation/timer stays mounted.
class AppUpdateNotice extends StatelessWidget {
  const AppUpdateNotice({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final updates = AppUpdateScope.maybeOf(context);
    final visible = updates?.showNotice ?? false;
    return Column(
      children: [
        Expanded(child: child),
        if (visible)
          Material(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text('새 버전 ${updates!.latest!.label}이 나왔어요.'),
                    ),
                    if (updates.linkFailed)
                      const Text('페이지를 열지 못했어요. 다시 시도해 주세요.'),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton(
                          onPressed: updates.dismiss,
                          child: const Text('나중에'),
                        ),
                        TextButton.icon(
                          onPressed: updates.openDownloadPage,
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('다운로드 사이트'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AppUpdateSettings extends StatelessWidget {
  const AppUpdateSettings({super.key});
  @override
  Widget build(BuildContext context) {
    final updates = AppUpdateScope.maybeOf(context);
    if (updates == null) return const SizedBox.shrink();
    final message = switch (updates.status) {
      AppUpdateStatus.idle => '앱 실행 시 새 버전을 확인합니다.',
      AppUpdateStatus.checking => '새 버전을 확인하고 있어요.',
      AppUpdateStatus.current => '최신 버전을 사용하고 있어요.',
      AppUpdateStatus.available => '새 버전 ${updates.latest!.label}을 받을 수 있어요.',
      AppUpdateStatus.unavailable => '새 버전을 확인하지 못했어요. 인터넷 연결 후 다시 시도해 주세요.',
      AppUpdateStatus.unsupported => 'APK 업데이트 안내는 Android에서 제공됩니다.',
      AppUpdateStatus.storeManaged =>
        'Google Play에서 설치한 앱은 Play 스토어에서 업데이트해 주세요.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '앱 업데이트',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          updates.installed == null
              ? '설치 버전을 확인할 수 없어요.'
              : '설치 버전 ${updates.installed!.label}',
        ),
        Text(message),
        if (updates.linkFailed) const Text('페이지를 열지 못했어요. 다시 시도해 주세요.'),
        const SizedBox(height: 8),
        if (updates.installed?.fromPlayStore ?? false)
          OutlinedButton.icon(
            onPressed: updates.openPlayStore,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Play 스토어 열기'),
          )
        else
          OutlinedButton.icon(
            onPressed:
                updates.gateway.supported &&
                    updates.status != AppUpdateStatus.checking
                ? () => updates.check(force: true)
                : null,
            icon: const Icon(Icons.refresh),
            label: const Text('새 버전 확인'),
          ),
        OutlinedButton.icon(
          onPressed: updates.openDownloadPage,
          icon: const Icon(Icons.open_in_new),
          label: const Text('다운로드 사이트'),
        ),
      ],
    );
  }
}
