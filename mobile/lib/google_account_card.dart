import 'package:material_ui/material_ui.dart';

import 'google_account.dart';
import 'study.dart';
import 'sync_service.dart';
import 'sync_views.dart';

class GoogleAccountCard extends StatelessWidget {
  const GoogleAccountCard({super.key, required this.controller});
  final StudyController controller;

  Future<void> end(
    BuildContext context,
    GoogleAccountSession session,
    bool revoke,
    SyncService? sync,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          revoke
              ? 'Google 연결을 해제할까요?'
              : session.gateway.isApple
              ? 'Apple 계정에서 로그아웃할까요?'
              : 'Google에서 로그아웃할까요?',
        ),
        content: Text(
          sync?.enabled ?? false
              ? '이 기기의 학습 기록은 유지되고 동기화만 멈춥니다. 계정에 저장된 기록도 그대로 있습니다.'
              : '이 기기의 학습 기록은 유지됩니다. 현재 기록은 계정별 클라우드에 저장된 상태가 아닙니다.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('계속'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      if (sync?.enabled ?? false) await sync!.disconnect();
      await controller.preferGoogleEntry(restoreNextLaunch: false);
      await session.signOut(revoke: revoke);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('로그아웃 설정을 저장하지 못했습니다. 다시 시도해 주세요.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = GoogleAccountScope.maybeOf(context);
    final user = session?.profile;
    final sync = SyncScope.maybeOf(context);
    final synced = sync?.active ?? false;
    if (session == null || user == null && !synced) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          session.gateway.isApple
              ? 'Apple 계정 연결됨'
              : user == null
              ? '계정 연결됨'
              : 'Google 계정 연결됨',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (user?.displayName?.isNotEmpty ?? false) Text(user!.displayName!),
        if (user != null && user.email.isNotEmpty)
          Text(
            user.email.replaceFirstMapped(
              RegExp(r'^([^@])[^@]*@'),
              (m) => '${m[1]}•••@',
            ),
          ),
        const SizedBox(height: 8),
        if (synced)
          SyncDetails(controller: controller, sync: sync!, session: session)
        else if (sync?.enabled ?? false) ...[
          // Signed in before this version had sync, or the session was lost.
          const Text(
            '아직 동기화를 시작하지 않아 기록이 이 기기에만 있어요. 계정을 한 번 더 확인하면 다른 기기에서도 이어집니다.',
            style: TextStyle(height: 1.7),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: session.busy || sync!.restoring
                ? null
                : () => startSync(context, session, sync, controller),
            icon: const Icon(Icons.sync),
            label: const Text('동기화 시작'),
          ),
        ] else
          const Text(
            'Google 계정 인증은 연결됐습니다. 학습 기록은 계속 이 기기에만 저장되며, 클라우드 동기화와 계정 기록 합치기는 서버 연결 후 제공됩니다.',
            style: TextStyle(height: 1.7),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: session.busy || controller.busy
                  ? null
                  : () => end(context, session, false, sync),
              child: Text(
                session.gateway.isApple ? 'Apple 로그아웃' : 'Google 로그아웃',
              ),
            ),
            if (!session.gateway.isApple)
              TextButton(
                onPressed: session.busy || controller.busy
                    ? null
                    : () => end(context, session, true, sync),
                child: const Text('Google 연결 해제'),
              ),
          ],
        ),
      ],
    );
  }
}
