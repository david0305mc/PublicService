import 'package:material_ui/material_ui.dart';

import 'google_account.dart';
import 'study.dart';

class GoogleAccountCard extends StatelessWidget {
  const GoogleAccountCard({super.key, required this.controller});
  final StudyController controller;

  Future<void> end(
    BuildContext context,
    GoogleAccountSession session,
    bool revoke,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(revoke ? 'Google 연결을 해제할까요?' : 'Google에서 로그아웃할까요?'),
        content: const Text(
          '이 기기의 학습 기록은 유지됩니다. 현재 기록은 계정별 클라우드에 저장된 상태가 아닙니다.',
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
    if (session == null || user == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Google 계정 연결됨',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (user.displayName?.isNotEmpty ?? false) Text(user.displayName!),
        Text(user.email),
        const SizedBox(height: 8),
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
                  : () => end(context, session, false),
              child: const Text('Google 로그아웃'),
            ),
            TextButton(
              onPressed: session.busy || controller.busy
                  ? null
                  : () => end(context, session, true),
              child: const Text('Google 연결 해제'),
            ),
          ],
        ),
      ],
    );
  }
}
