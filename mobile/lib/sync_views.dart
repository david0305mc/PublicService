import 'package:material_ui/material_ui.dart';

import 'google_account.dart';
import 'study.dart';
import 'sync_api.dart';
import 'sync_service.dart';

/// Signs in with Google and, in builds with sync, opens the account's records.
/// If the account cannot be opened the Google login is undone as well.
Future<bool> signInWithGoogle(
  GoogleAccountSession session,
  SyncService? sync,
  StudyController controller, {
  bool again = false,
}) => session.signIn(
  again: again,
  saveEntry: (profile) async {
    final apple = session.gateway.isApple;
    if (apple && !(sync?.enabled ?? false)) {
      throw const SyncException(SyncProblem.server);
    }
    if (sync != null && sync.enabled) {
      final token = profile.idToken;
      if (token == null) throw const SyncException(SyncProblem.login);
      await sync.connect(token, appleUser: apple ? profile.id : null);
    }
    try {
      await controller.preferGoogleEntry();
    } catch (_) {
      if (sync?.connected ?? false) await sync!.disconnect();
      rethrow;
    }
  },
);

/// Asks once after signing in whether this phone's guest records belong to the
/// account. Until the answer is yes they stay separate.
Future<void> offerGuestMerge(
  NavigatorState navigator,
  SyncService sync,
  StudyController controller,
) async {
  // Join only after the account's own records have arrived.
  if (!sync.connected ||
      sync.lastSyncedAt == null ||
      !controller.guestHasRecords ||
      !navigator.mounted) {
    return;
  }
  final join = await showDialog<bool>(
    context: navigator.context,
    builder: (context) => AlertDialog(
      title: const Text('이 기기의 기록을 계정에 합칠까요?'),
      content: const Text(
        '로그인하기 전에 이 기기에서 공부한 기록이 있어요. 합치면 다른 기기에서도 이어집니다.\n\n다른 사람의 기록이라면 합치지 마세요. 합치지 않은 기록은 그대로 보관되고, 마이페이지에서 나중에 합칠 수 있어요.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('합치지 않기'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('합치기'),
        ),
      ],
    ),
  );
  if (join != true) return;
  try {
    await sync.mergeGuest();
  } catch (_) {
    if (navigator.mounted) {
      _say(navigator.context, '기록을 합치지 못했어요. 두 기록 모두 그대로 있습니다.');
    }
  }
}

/// Opens a new server session for someone who is already signed in to Google.
Future<void> startSync(
  BuildContext context,
  GoogleAccountSession session,
  SyncService sync,
  StudyController controller,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final done = await signInWithGoogle(session, sync, controller, again: true);
  if (done) {
    await offerGuestMerge(navigator, sync, controller);
  } else if (context.mounted && session.message != null) {
    _say(context, session.message!);
  }
}

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Where the records on screen are kept, for the app bar.
String storageLabel(BuildContext context, StudyController controller) {
  if (SyncScope.maybeOf(context)?.active ?? false) return '계정 · 동기화';
  if (GoogleAccountScope.maybeOf(context)?.signedIn ?? false) {
    return GoogleAccountScope.maybeOf(context)!.gateway.isApple
        ? 'Apple · 기기 저장'
        : 'Google · 기기 저장';
  }
  return controller.account == null ? '게스트 · 기기 저장' : '로그아웃 · 기기 저장';
}

String syncTime(int at, DateTime now) {
  final time = DateTime.fromMillisecondsSinceEpoch(at);
  final clock =
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  return dayKey(time) == dayKey(now)
      ? '오늘 $clock'
      : '${time.year == now.year ? '' : '${time.year}년 '}${time.month}월 ${time.day}일 $clock';
}

/// Sync state and actions inside the account card.
class SyncDetails extends StatelessWidget {
  const SyncDetails({
    super.key,
    required this.controller,
    required this.sync,
    required this.session,
  });
  final StudyController controller;
  final SyncService sync;
  final GoogleAccountSession session;

  Future<void> _delete(BuildContext context) async {
    final keep = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('계정과 서버 기록을 삭제할까요?'),
        content: Text(
          '서버에 저장된 계정과 학습 기록을 바로 삭제합니다. 되돌릴 수 없고, 다른 기기의 로그인도 끊깁니다. 다른 기기 안에 저장된 기록은 그 기기에 남습니다.\n\n이 기기의 기록은 어떻게 할까요?${session.gateway.isApple ? '\n\n삭제 후 iPhone 또는 iPad의 설정 → Apple 계정 → Apple로 로그인에서 스마트 기출 연결도 해제해 주세요.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('이 기기 기록도 삭제'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('이 기기 기록은 남기기'),
          ),
        ],
      ),
    );
    if (keep == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await sync.deleteAccount(keepRecords: keep);
      await controller.preferGoogleEntry(restoreNextLaunch: false);
      await session.signOut(revoke: true);
      messenger.showSnackBar(
        const SnackBar(content: Text('계정과 서버 기록을 삭제했어요.')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is SyncException
                ? '계정을 삭제하지 못했어요. 인터넷 연결과 로그인을 확인하고 다시 시도해 주세요.'
                : '삭제한 뒤 이 기기를 정리하지 못했어요. 앱을 다시 열어 주세요.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final syncing = sync.status == SyncStatus.syncing;
    final expired = sync.status == SyncStatus.needsLogin;
    final at = sync.lastSyncedAt;
    final problem = sync.problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            syncing
                ? '동기화하는 중…'
                : at == null
                ? '아직 동기화하지 않았어요.'
                : '마지막 동기화: ${syncTime(at, DateTime.now())}',
            style: const TextStyle(fontWeight: FontWeight.w600, height: 1.7),
          ),
        ),
        if (!syncing && sync.pending > 0)
          Text(
            '아직 올리지 않은 변경 ${sync.pending}개',
            style: const TextStyle(height: 1.7),
          ),
        if (problem != null)
          Text(syncProblemText(problem), style: const TextStyle(height: 1.7)),
        const Text(
          '복습·일별 학습 요약·포인트·즐겨찾기·책장·이어 풀기 위치·시험 설정·모의고사 점수는 자동 동기화됩니다. 개별 답안과 진행 중인 모의고사는 이 기기에만 남아요. 2년 동안 동기화하지 않으면 서버 기록은 자동으로 삭제되고, 이 기기의 기록은 남아요.',
          style: TextStyle(fontSize: 13, height: 1.7),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: syncing || session.busy
              ? null
              : expired
              ? () => startSync(context, session, sync, controller)
              : () => sync.sync(),
          icon: Icon(expired ? Icons.login : Icons.sync),
          label: Text(expired ? '다시 로그인' : '지금 동기화'),
        ),
        if (controller.guestHasRecords && !expired)
          TextButton(
            onPressed: syncing || at == null
                ? null
                : () => offerGuestMerge(
                    Navigator.of(context, rootNavigator: true),
                    sync,
                    controller,
                  ),
            child: const Text('로그인 전 기록 합치기'),
          ),
        if (!expired)
          TextButton(
            onPressed: syncing || controller.busy
                ? null
                : () => _delete(context),
            child: const Text('계정과 서버 기록 삭제'),
          ),
      ],
    );
  }
}

/// Shown when the records on screen belong to an account that is signed out.
class SignedOutAccountCard extends StatelessWidget {
  const SignedOutAccountCard({super.key});
  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '로그아웃한 계정의 기록이에요',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      SizedBox(height: 8),
      Text(
        '지금 공부한 내용은 이 기기에 저장됩니다. 같은 계정으로 다시 로그인하면 이어서 동기화해요. 다른 계정으로 로그인해도 이 기록과 섞이지 않습니다.',
        style: TextStyle(height: 1.7),
      ),
    ],
  );
}
