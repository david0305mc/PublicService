import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'study.dart';
import 'study_brand.dart';
import 'google_account.dart';
import 'privacy_links.dart';
import 'sync_service.dart';
import 'sync_views.dart';

/// Android offers Google, iOS offers Apple; both offer guest entry.
/// Learning records stay device-local until a separate server migration flow.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.controller,
    required this.onGuest,
    this.onGoogleConnected,
  });
  final StudyController controller;
  final Future<void> Function() onGuest;
  final VoidCallback? onGoogleConnected;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool working = false;

  Future<void> enterAccount() async {
    final session = GoogleAccountScope.maybeOf(context);
    if (session == null || !session.supported) {
      await explainProvider(
        defaultTargetPlatform == TargetPlatform.iOS ? 'Apple' : 'Google',
      );
      return;
    }
    if (working || session.busy || session.restoring) return;
    setState(() => working = true);
    final sync = SyncScope.maybeOf(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final connected = await signInWithGoogle(session, sync, widget.controller);
    if (mounted) {
      setState(() => working = false);
      if (connected) widget.onGoogleConnected?.call();
    }
    if (connected && sync != null) {
      await offerGuestMerge(navigator, sync, widget.controller);
    }
  }

  Future<void> explainProvider(String provider) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('$provider 로그인 연결 준비 중'),
      content: const Text(
        '아직 계정 인증이 연결되지 않았습니다. 지금은 게스트로 모든 현재 학습 기능을 이용할 수 있어요.\n\n'
        '로그인 기능이 연결되면 동의를 받은 뒤 기기의 학습 기록을 계정 기록과 합칩니다. 현재 기록은 그대로 유지됩니다.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('확인'),
        ),
      ],
    ),
  );

  Future<void> enterGuest() async {
    if (working) return;
    setState(() => working = true);
    try {
      final session = GoogleAccountScope.maybeOf(context);
      final sync = SyncScope.maybeOf(context);
      if (sync?.connected ?? false) await sync!.disconnect();
      if (session != null && !await session.signOut()) return;
      await widget.onGuest();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('시작 설정을 저장하지 못했습니다. 기존 기록은 유지됩니다. 다시 시도해 주세요.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = GoogleAccountScope.maybeOf(context);
    final syncOn = SyncScope.maybeOf(context)?.enabled ?? false;
    final showGoogle =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final showApple = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    return Scaffold(
      appBar: AppBar(title: const Text('시작하기')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: pine,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: StudyMark(),
                          ),
                          Text(
                            '스마트 기출',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 10),
                          Text(
                            '나만의 속도로,\n오늘의 한 문제부터.',
                            style: TextStyle(
                              fontSize: 19,
                              height: 1.45,
                              color: mint,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Text(
                      '학습을 시작할 방법을 선택해 주세요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(height: 1.6),
                    ),
                    const SizedBox(height: 16),
                    if (showGoogle)
                      OutlinedButton(
                        key: const ValueKey('google-sign-in'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 54),
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black87,
                        ),
                        onPressed:
                            working ||
                                (session?.busy ?? false) ||
                                (session?.restoring ?? false)
                            ? null
                            : enterAccount,
                        child: const Text('Google로 계속하기'),
                      ),
                    if (showApple)
                      FilledButton.icon(
                        key: const ValueKey('apple-sign-in'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 54),
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: working || (session?.busy ?? false)
                            ? null
                            : enterAccount,
                        icon: const Icon(Icons.apple),
                        label: const Text('Apple로 계속하기'),
                      ),
                    if (showGoogle || showApple) ...[
                      const SizedBox(height: 10),
                      Text(
                        showApple && (!(session?.supported ?? false) || !syncOn)
                            ? 'Apple 로그인은 연결 준비 중입니다. 지금은 게스트로 시작해 주세요.'
                            : (session?.supported ?? false) && syncOn
                            ? '로그인하면 복습·일별 학습 요약·포인트·즐겨찾기·책장·이어 풀기 위치·시험 설정·모의고사 점수가 계정에 저장되어 다른 기기에서도 이어집니다. 이 기록은 미국에 있는 서버에 보관돼요.'
                            : (session?.supported ?? false)
                            ? 'Google 계정으로 연결할 수 있습니다. 학습 기록은 이 기기에 저장됩니다.'
                            : 'Google 로그인은 연결 준비 중입니다.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13, height: 1.6),
                      ),
                    ],
                    if (showGoogle && (session?.restoring ?? false))
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          '이전 Google 연결을 확인하고 있어요. 게스트로도 시작할 수 있습니다.',
                        ),
                      ),
                    if ((showGoogle || showApple) && session?.message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          session!.message!,
                          style: const TextStyle(height: 1.6),
                          semanticsLabel: session.message,
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Divider(),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('guest-sign-in'),
                      onPressed: working ? null : enterGuest,
                      icon: working
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.person_outline),
                      label: Text(working ? '시작하는 중…' : '게스트로 시작하기'),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '게스트는 인터넷 없이 학습할 수 있어요.\n기록은 이 기기에 저장되며 서버로 자동 전송되지 않습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(height: 1.6),
                    ),
                    if (widget.controller.attempts.isNotEmpty ||
                        widget.controller.bookmarks.isNotEmpty ||
                        widget.controller.session != null ||
                        widget.controller.state['mobileMock'] != null) ...[
                      const SizedBox(height: 16),
                      const Text(
                        '이 기기의 기존 학습 기록을 그대로 이어갑니다.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.6,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text(
                      '앱을 삭제하거나 기기를 잃어버리면 게스트 기록을 복구할 수 없어요.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, height: 1.6),
                    ),
                    const SizedBox(height: 18),
                    const PrivacyLinks(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
