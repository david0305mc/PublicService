# 버튼으로 서명 APK 빌드하기

## 자동 연결 실증 (2026-12-30)

[39번 APK 빌드](https://github.com/david0305mc/PublicService/actions/runs/52677520372) 성공 후 [공개 작업](https://github.com/david0305mc/PublicService/actions/runs/52678492787)이 자동 실행되어 `android-v0.3.2-5-build39`를 공개했다. 다운로드 페이지가0.3.2/124.5MB를 표시하고 실제 버튼으로 받은124,455,403B APK의 해시·기존 서명이 일치함을 확인했다. SHA-256: `5af77957e7e876973605793be5baba8c87bee0a31d4c3443c5338798df801d5e`.

초안 생성 직후 목록 재조회 실패를 방지하기 위해 생성 응답의 ID를 업로드/공개에 직접 사용한다. 이번 검증에서 사이트 재배포나 수동 공개는 수행하지 않았다.

## 빌드 성공 후 자동 공개

[Android APK (manual)](https://github.com/david0305mc/PublicService/actions/workflows/mobile.yml)에서 **Run workflow → main → Run workflow**를 누르면 빌드·검증을 시작한다. push/PR/예약 빌드는 없다.

1. 앱 콘텐츠·이미지·웹 고정 검사와 Flutter 정적 분석/테스트를 통과한다.
2. 기존 키로 서명한 APK와 검증 보고서를 Actions 아티팩트에 보관한다.
3. 원본 빌드가 성공으로 완료되면 `workflow_run`이 [Publish Android APK](https://github.com/david0305mc/PublicService/actions/workflows/publish-apk.yml)를 자동 실행한다.
4. 공개 작업은 **같은 APK를 재빌드/재서명하지 않고** 출처 실행·커밋·파일 해시·패키지·버전·기존 인증서를 재검증한다.
5. 성공하면 `android-v버전-코드-build실행번호`의 공개 릴리스에 `smart-gichul.apk`, `release.json`, `verification.json`, `SHA256SUMS.txt`를 등록하고 최신 릴리스로 지정한다.
6. 기존 다운로드 페이지는 Releases latest 링크와 공개 API를 사용하므로 다음 접속/새로고침 때 최신 APK와 버전·크기·해시를 표시한다. 사이트 재배포나 웹 학습 화면 변경은 필요하지 않다.

실패·취소·다른 브랜치/fork/다른 워크플로의 빌드는 공개하지 않는다. 이전 실행 재시도 또는 더 낮은 앱 빌드번호가 이미 공개한 최신 APK를 되돌리지 못하게 한다. 공개 파일은 덮어쓰지 않으며 중단된 초안은 같은 해시인 경우만 이어서 처리한다. 동일한 빌드를 다시 처리해도 중복 릴리스를 만들지 않는다.

최신 APK 주소는 `https://github.com/david0305mc/PublicService/releases/latest/download/smart-gichul.apk`이다. 공개 릴리스는 Actions 아티팩트의14일 만료와 별도로 유지된다. **빌드 작업에는 읽기 권한과 기존 서명 Secret만, 공개 작업에는 actions 읽기/contents 쓰기 권한만** 부여한다. 공개 단계에는 서명키·암호·별도 PAT를 전달하지 않고 main의 검증된 스크립트를 실행한다. Play 스토어 업로드/출시는 수행하지 않는다.

## 공개 작업만 다시 실행하기

빌드가 성공했지만 후속 공개가 실패하면 [Publish Android APK](https://github.com/david0305mc/PublicService/actions/workflows/publish-apk.yml)의 **Run workflow**에서 `main`과 원본 성공 빌드의 숫자 Run ID를 입력한다. 고정된 과거 Run ID 기본값은 없다. 실패 원인을 해결한 뒤 유효한 원본 아티팩트가 남아 있는14일 이내에 재시도한다. 이미 더 최신 빌드가 공개됐으면 기존 최신본을 유지하고 Summary에 건너뛴 사유를 남긴다.

이번 설정 이전에 완료된 빌드는 새 완료 이벤트를 발생시키지 않으므로 자동 소급 공개하지 않는다. 다음 수동 빌드의 성공부터 자동 공개가 적용된다.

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

기존 키 지문 `158bbaf1887fc67011a027a2eca0d97f4d8e7ec6d7e5c975cb6120b9647c7e60`과 빌드 전후 인증서를 비교한다. 키는 임시 디렉터리에600권한으로 만들고 성공·실패·취소 후 제거한다. 서명 비밀은 빌드 단계에서만 전달하며 결과물에는 APK·검증JSON·해시만 포함한다. 외부 Actions는 커밋SHA에 고정하며 빌드 토큰은 읽기 전용이다. 후속 공개 작업만 contents 쓰기 권한을 사용한다.

`verification.json`은 문항/이미지 개수, 콘텐츠 버전, APK 해시, 인증서 지문과 소스 커밋을 기록한다. 앱 버전/빌드번호는 `mobile/pubspec.yaml`의 값을 사용한다. 스토어에 새 버전을 올릴 때는 빌드번호를 소스에서 올린다. Actions 빌드 성공 후 별도 공개 워크플로까지 성공해야 다운로드 페이지가 새 공개본을 연결한다. 공개 작업이 실패하면 기존 최신본을 유지한다.

## 오류 확인

- **Check signing configuration** 실패: 두 Secret을 등록한다. 등록 전에는 서명 APK를 만들 수 없으며 다른 키로 대체하지 않는다.
- 키/암호 또는 인증서 불일치: 기존 키체인 값 두 개를 다시 등록한다. 새 키를 생성하지 않는다.
- SDK 설치: 폐기된 Android `tools` 패키지 대신 platform-tools·Android36·build-tools36·NDK28·CMake를 명시한다. 기존 Actions 실패의 `Failed to find package 'tools'`를 이 설정으로 수정했다.
- 테스트/콘텐츠 오류: 해당 커밋을 수정한 뒤 다시 실행한다. 실패한 빌드는 다운로드 가능한 릴리스로 게시하지 않는다.

실제 원격 서명 빌드와 자동 공개 성공 여부는 각각의 Actions 실행에서 확인한다. 로컬 테스트는 CI 서명 파일 정리와 기존 인증서 검사, 공개 조건·구버전 보호·초안 재개 경로를 검증한다. 이번 자동 연결 설정은 다음 수동 APK 빌드부터 적용된다.

구현 검증(2026-12-27): actionlint 문법 검사, 서명 도구 단위 테스트4개를 포함한 Python96개, 앱 콘텐츠 Node8개, JS112파일 구문 검사 통과. 기존 서명 APK로 다운로드 결과물 구성·인증서·4,755문항·이미지439개 무결성을 확인했다. 비밀값 등록 도우미는 실제 키를 복사하거나 GitHub에 등록하는 작업을 실행하지 않았다.

## 한능검 오프라인 이미지 검사 (2027-01-02)

빌드 50·51에서 한능검이 문항 본문에 직접 쓰지 않는 경로가 미참조 이미지로 분류됐다. 검증기는 APK의 `content/hann-papers.json`과 저장소 파일이 일치하는지 확인하고, 회차별 문항·공통 지문·이미지 전용 시험지 좌표로 참조 목록을 만든다. 본문의 직접 참조와 합친 목록이 이미지 원장과 일치해야 하며 파일별 크기와 SHA-256 검사도 유지한다.

38개 회차의 원본과 정답을 대조한 뒤 같은 영역·해상도로 1,908장을 다시 생성했다. 흑백은 16단계, 컬러는 WebP 품질 75를 사용한다. 합계는 124,993,762바이트에서 74,228,210바이트로 줄었다. 심화 74회 27번 지도, 기본 79회 27번 도면, 기본 55회 36번 사진 등을 표본 확인했다. 재생성 시 `scripts/embed-mobile-hann.py`를 사용해 이미지 묶음과 `hann-offline.json`을 함께 갱신한다. 검증기 회귀 테스트는 `python3 tests/test_verify_mobile_apk.py`로 실행한다.
