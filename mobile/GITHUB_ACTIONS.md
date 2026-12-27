# 버튼으로 서명 APK 빌드하기

## 검증한 APK를 GitHub Releases에 공개

빌드가 성공하면 [Publish Android APK](https://github.com/david0305mc/PublicService/actions/workflows/publish-apk.yml)를 연다. **Run workflow**에서 `main`과 성공한 빌드의 숫자 Run ID를 입력한다. 처음 검증한 실행은 `52050890229`이다.

이 작업은 해당 Actions의 APK를 그대로 가져와 원본 실행·커밋·파일 해시·패키지·버전·기존 인증서를 재검증한다. APK를 다시 빌드하거나 서명하지 않는다. 성공하면 `android-v버전-코드-build실행번호` 태그의 공개 릴리스에 `smart-gichul.apk`, `release.json`, `verification.json`, `SHA256SUMS.txt`를 등록한다. 기존에 공개한 파일은 덮어쓰지 않는다. 중단된 초안은 같은 파일 해시를 확인해 이어서 처리한다.

최신 APK 주소는 `https://github.com/david0305mc/PublicService/releases/latest/download/smart-gichul.apk`이다. 공개 릴리스는 Actions 아티팩트의14일 만료와 별도로 유지된다. 게시 작업에만 GitHub의 실행용 토큰으로 contents 쓰기 권한을 주고, 서명키나 별도 PAT는 전달하지 않는다. 빌드와 공개 모두 수동 버튼이며 스토어 출시는 수행하지 않는다.

[Android APK (manual)](https://github.com/david0305mc/PublicService/actions/workflows/mobile.yml)에서 **Run workflow → main → Run workflow**를 누른다. 기존 자동 push/PR Android·iOS 빌드는 이 수동 Android 워크플로로 교체했다. 예약 실행·스토어 업로드·다운로드 사이트 배포는 없다.

## 처음 한 번: 기존 서명 키 등록

기존 업로드 키가 있는 이 Mac에서 아래 명령을 실행한다. 연결된 GitHub 도구는 Secrets 등록을 지원하지 않으므로 이 단계는 소유자가 로그인한 브라우저에서 진행해야 한다.

```sh
python3 scripts/configure-android-actions.py
```

1. `SETUP`을 입력하면 기존 macOS 키체인 항목을 사용해 키의 Base64 표현을 클립보드에 복사하고 GitHub의 **New repository secret** 페이지를 연다.
2. **Name**에 `SMART_GICHUL_UPLOAD_KEYSTORE_BASE64`를 입력하고, **Secret**에는 클립보드 값을 붙여넣고 **Add secret**을 누른다.
3. 터미널에 `SAVED`를 입력하면 암호를 클립보드로 복사하고 다음 등록 페이지를 연다.
4. **Name**에 `SMART_GICHUL_UPLOAD_PASSWORD`, **Secret**에 클립보드 값을 붙여넣고 **Add secret**을 누른다.
5. 다시 `SAVED`를 입력하면 클립보드를 비운다. 두 항목이 [Actions secrets](https://github.com/david0305mc/PublicService/settings/secrets/actions)에 있는지 확인한다.

이 명령은 키·암호를 터미널/파일/명령줄 인수에 출력·저장하지 않는다. 클립보드 기록/동기화 기능은 끄고 실행하며 값을 채팅에 보내지 않는다. Base64 자체는 암호화가 아니며 GitHub Secret에만 등록한다. 기존 항목을 새로 만들거나 서명 키를 교체하지 않는다. 준비가 중단됐다면 두 항목을 모두 확인한 뒤 빌드한다.

## 빌드와 다운로드

1. **Actions → Android APK (manual) → Run workflow**에서 `main`을 선택한다. 다른 브랜치나 fork에서는 서명 작업을 실행하지 않는다.
2. 오프라인 콘텐츠 생성·원장/이미지/웹 고정 검사, Flutter 정적분석·전체 테스트 후 기존 인증서와 일치하는 키로 릴리스 APK를 만든다. 원본 PDF는 CI에 업로드하지 않고 저장소의 검토 완료 앱 JSON과 이미지를 사용한다.
3. 초록색 성공 표시가 나오면 해당 실행을 연다.
4. **Summary의 Download APK and verification report** 또는 하단 **Artifacts → smart-gichul-android-실행번호**를 누른다. GitHub에 로그인해야 다운로드할 수 있다.
5. ZIP을 풀면 `smart-gichul-버전-빌드번호-커밋.apk`, `verification.json`, `SHA256SUMS.txt`가 있다. APK를 Android 휴대폰으로 옮겨 설치한다. 아티팩트 보관 기간은14일이다.

기존 키 지문 `158bbaf1887fc67011a027a2eca0d97f4d8e7ec6d7e5c975cb6120b9647c7e60`과 빌드 전후 인증서를 비교한다. 키는 임시 디렉터리에600권한으로 만들고 성공·실패·취소 후 제거한다. 서명 비밀은 빌드 단계에서만 전달하며 결과물에는 APK·검증JSON·해시만 포함한다. Actions는 커밋SHA에 고정하고 GitHub 토큰은 읽기 권한만 사용한다.

`verification.json`은 문항/이미지 개수, 콘텐츠 버전, APK 해시, 인증서 지문과 소스 커밋을 기록한다. 앱 버전/빌드번호는 `mobile/pubspec.yaml`의 값을 사용한다. 스토어에 새 버전을 올릴 때는 빌드번호를 소스에서 올린다. Actions에서 만든 APK는 기존 다운로드 페이지로 자동 전송되지 않는다.

## 오류 확인

- **Check signing configuration** 실패: 두 Secret을 등록한다. 등록 전에는 서명 APK를 만들 수 없으며 다른 키로 대체하지 않는다.
- 키/암호 또는 인증서 불일치: 기존 키체인 값 두 개를 다시 등록한다. 새 키를 생성하지 않는다.
- SDK 설치: 폐기된 Android `tools` 패키지 대신 platform-tools·Android36·build-tools36·NDK28·CMake를 명시한다. 기존 Actions 실패의 `Failed to find package 'tools'`를 이 설정으로 수정했다.
- 테스트/콘텐츠 오류: 해당 커밋을 수정한 뒤 다시 실행한다. 실패한 빌드는 다운로드 가능한 릴리스로 게시하지 않는다.

실제 GitHub 서명 빌드 검증은 두 Secret 등록 후 첫 실행에서 확인해야 한다. 로컬 테스트는 CI 서명 파일 권한·성공/실패/취소 정리와 기존 인증서 검사 경로를 검증한다.

구현 검증(2026-12-27): actionlint 문법 검사, 서명 도구 단위 테스트4개를 포함한 Python96개, 앱 콘텐츠 Node8개, JS112파일 구문 검사 통과. 기존 서명 APK로 다운로드 결과물 구성·인증서·4,755문항·이미지439개 무결성을 확인했다. 비밀값 등록 도우미는 실제 키를 복사하거나 GitHub에 등록하는 작업을 실행하지 않았다.
