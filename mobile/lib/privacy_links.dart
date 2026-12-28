import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

const privacyPolicyUrl = 'https://david0305mc.github.io/smart-gichul-privacy/';
const accountDeletionUrl =
    'https://david0305mc.github.io/smart-gichul-privacy/delete-account.html';

class PrivacyLinks extends StatelessWidget {
  const PrivacyLinks({super.key});

  Future<void> _open(BuildContext context, String url) async {
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Provider details can contain private information; show only a summary.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('안내 페이지를 열지 못했습니다. 잠시 후 다시 시도해 주세요.')),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: () => _open(context, privacyPolicyUrl),
        icon: const Icon(Icons.privacy_tip_outlined),
        label: const Text('개인정보처리방침'),
      ),
      OutlinedButton.icon(
        onPressed: () => _open(context, accountDeletionUrl),
        icon: const Icon(Icons.person_remove_outlined),
        label: const Text('계정·데이터 삭제 요청'),
      ),
    ],
  );
}
