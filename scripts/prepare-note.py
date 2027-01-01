"""Prepare a disposable Android closed-test checkout. Never edit a developer checkout."""
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
if sys.argv[1:] != ['--disposable'] or (root/'.git').exists() or not (root/'.note-build').exists():
    sys.exit('Use only in an isolated export with the .note-build marker.')

def replace(file, before, after):
    path = root / file
    text = path.read_text()
    if text.count(before) != 1:
        sys.exit(f'Check Note variant mapping for {file}')
    path.write_text(text.replace(before, after))

old = 'kr.smartgichul.app'
new = 'kr.smartgichul.note'
replace('mobile/android/app/build.gradle.kts', f'applicationId = "{old}"', f'applicationId = "{new}"')
# Keep the original Kotlin namespace and matching Flutter method channel.
replace('mobile/android/app/src/main/AndroidManifest.xml', 'android:label="스마트 기출"', 'android:label="기출노트"')
replace('mobile/lib/app_update.dart', old, new)
replace('mobile/test/app_update_test.dart', old, new)
replace('scripts/ci-android-apk.py', "b'kr.smartgichul.app' not in manifest", "b'kr.smartgichul.note' not in manifest")
for folder in ['lib', 'test']:
    for p in (root/'mobile'/folder).rglob('*.dart'):
        src = p.read_text()
        if '스마트 기출' in src:
            p.write_text(src.replace('스마트 기출 0.2.0','기출노트').replace('스마트 기출','기출노트'))

# No OAuth credentials are registered for this package. Keep guest study available.
replace('mobile/lib/google_account.dart', '!kIsWeb && defaultTargetPlatform == TargetPlatform.android;', 'false;')
replace('mobile/lib/login_screen.dart', 'final showGoogle =\n        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;', 'final showGoogle = session?.supported ?? false;')
replace('mobile/lib/login_screen.dart', '학습을 시작할 방법을 선택해 주세요.', '학습 기록은 이 기기에 저장됩니다.')
replace('mobile/lib/my_page.dart', 'if (!(sync?.active ?? false) && !google)', 'if ((GoogleAccountScope.maybeOf(context)?.supported ?? false) && !google)')
replace('mobile/lib/google_account.dart', "import 'package:flutter/foundation.dart';\n", '')

# This offline package has no account, server sync or direct APK updates on Play installs.
replace('mobile/android/app/src/main/AndroidManifest.xml', '<application', '<application android:allowBackup="false"')
replace('mobile/lib/privacy_links.dart', "smart-gichul-privacy/';", "smart-gichul-privacy/note.html';")
replace('mobile/lib/privacy_links.dart', 'smart-gichul-privacy/delete-account.html', 'smart-gichul-privacy/note.html#delete')
replace('mobile/lib/privacy_links.dart', '계정·데이터 삭제 요청', '학습 기록 삭제 안내')
