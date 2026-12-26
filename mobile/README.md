# 스마트 기출 Flutter 앱

사용자 최신 지시: APK/AAB 빌드·서명·검증·교체는 중단한다. 앱 콘텐츠/소스 구현·테스트·GitHub 반영은 계속한다. 아래 APK 안내는 과거 기록 또는 명시 요청 시 참고용이며 현재 완료 조건이 아니다.


웹 Sites27을 고정하고 **앱만 수정**합니다. 기존 웹과 **같은 Git 저장소**의 `mobile/`에서 Android·iOS 앱을 개발합니다. 웹 소스는 루트에 유지하고 앱 화면·저장소는 Dart로 구현합니다. WebView 앱이 아니며 문항의 HTML/MathML은 Flutter 위젯으로 표시합니다.

## 실행

Flutter **3.50.4 stable / Dart 3.14.4**에서 검증합니다. 저장소 루트에서:

```sh
npm ci
npm run mobile:content
cd mobile
flutter pub get
flutter run
```

`flutter devices`로 기기를 확인하고 `flutter run -d <device-id>`로 선택합니다. Android는 JDK 17·Android SDK 36·NDK 28.2.13676358, iOS는 Mac·Xcode가 필요합니다. Flutter가 생성한 프로젝트는 iOS 15 이상·Android API 24 이상을 대상으로 합니다. 스토어 업로드 시점의 SDK 요구사항은 별도로 확인합니다.

이 작업에서 내려받은 SDK는 루트 `.deployment/flutter-sdk/`, Android 도구는 `.deployment/android-sdk/`에 있으며 Git에서 제외합니다. 다른 PC에서는 Flutter·Android 개발 환경을 설치합니다. 전역 PATH나 Unity 설치는 변경하지 않습니다.

## 구현한 기능

0.3.1(4)은 홈·학습자료실·내 책장·복습·마이페이지를 제공합니다. 내 시험(직렬·시행처)을 선택하면 실제 수록된 시험지를 먼저 표시합니다. 시험지별 책장 담기·진행률·이어 풀기·다시 풀기를 지원하며 다른 시험지나 복습을 시작해도 개별 풀이 위치를 보관합니다.

오늘 복습은 복습일이 지난 문항을 우선하고 5·10·20문항 단위로 시작합니다. 예상 시간은 유효한 실제 풀이 시간 표본이 세 개 이상일 때만 표시합니다. 마지막 백업 파일 생성일은 이 기기에 별도 저장하며 외부 저장 완료로 표현하지 않습니다. 오류 제보는 문항 ID·책형·공식 출처·작성 내용을 복사하거나 사용자가 고른 앱으로 공유합니다. 개발자에게 자동 전송하지 않습니다.

- 전체 공개 기출·예제 4,475문항(공식4,439+예제36, 공인중개사1차80·2차119 포함)과 승인 이미지439개를 앱 생성 데이터에 포함(현재 APK는 이전4360문항 유지)
- 과목·출제 연도·시행처·지문 검색·예제 포함 여부로 학습 범위 선택
- 공식 최종정답 기준 채점, 복수 정답·채점 제외 문항 처리
- 자체 해설·선지 해설·원문 밑줄·수식·도면 확대와 공식 출처 링크
- SQLite 트랜잭션으로 풀이·확신도·복습 간격·즐겨찾기·이어 풀기 저장
- 오답·복습일·즐겨찾기 목록과 과목별 학습 기록
- 웹 JSON 백업 가져오기, 시스템 공유로 백업 내보내기, 가져오기 전 기록 복원
- 게스트 상태·기기 저장 안내, 백업 합치기/교체, 합치기 전 기록으로 되돌리기

SQLite 저장이 성공한 뒤에 화면 상태를 반영합니다. 앱 삭제·기기 분실에 대비해 백업을 직접 보관해야 합니다. 앱 업데이트는 기기 내 데이터베이스를 유지하지만 삭제 후 재설치를 보장하지는 않습니다.

원본 PDF 전체를 앱에 넣지는 않습니다. 기존 문자 전사 문항 중 표·그림·기호 확인에 공식 원본이 필요한 경우 온라인 원본 링크를 안내합니다. 포함된 문제·해설·이미지는 네트워크 요청 없이 표시합니다.

## 공유 데이터와 빌드

```sh
# 루트에서: 앱 전용 검토 데이터만 갱신
npm run mobile:realtor
npm run mobile:content
npm run mobile:content:check

cd mobile
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --simulator --debug --no-codesign
```

`scripts/export-mobile.mjs`가 읽기 전용 기존 저작 데이터와 `mobile/content/` 앱 자료에서 직접 문항을 생성하고 웹 고정파일·승인 이미지의 SHA-256·크기를 확인하여 검토된 문항과 이미지만 `mobile/assets/bank/`에 생성합니다. 원본 자료, 검수 대기 자료, 관리자 API, 로그인 정보, 사용자 기록은 내보내지 않습니다. 생성 자산은 중복 커밋하지 않으며 CI·새 체크아웃에서는 **먼저 `npm run mobile:content`**를 실행합니다. `pubspec.yaml`의 생성 구역은 이미지 하위 폴더 등록용이므로 직접 편집하지 않습니다.

`pubspec.lock`은 앱의 의존성을 고정하므로 커밋합니다. `html` 0.15.6 고정은 `flutter_html` 3의 내부 query selector API 호환성 때문입니다. 패키지 갱신 시 문항·수식·도면 테스트를 함께 실행해야 합니다.

## 서버와 기록 호환성

앱 전용 API·D1은 저장소의 [`backend/`](../backend/README.md)에 개발·운영으로 분리했습니다. 운영 API는 `https://gongbu-api.cloudflare-control-room.workers.dev`, 개발 API는 `https://gongbu-api-dev.cloudflare-control-room.workers.dev`입니다. Google·Apple Client ID 발급 전에는 개인 API가 잠겨 있으며, 현재 Flutter 앱에 로그인 화면·자동 동기화는 아직 연결하지 않았습니다.

현재 Worker·D1을 웹에서 그대로 유지합니다. 앱의 초기 버전은 **기기 내 저장 방식**이며 계정 로그인·서버 동기화는 아직 구현하지 않았습니다. 앱은 학습 기록을 서버로 자동 전송하지 않습니다.

기존 `/api/progress`는 Sites가 주입하는 `oai-authenticated-user-id`와 동일 출처 검증에 의존합니다. Flutter가 임의로 이 헤더를 보내거나 웹 인증 검사를 제거하는 방식으로 연결하면 안 됩니다. 앱 동기화를 추가할 때는 먼저 Sites의 지원 범위를 확인하고, 검증 가능한 모바일 로그인·토큰 수명·철회·사용자 ID 매핑·충돌 처리·계정 삭제를 설계해야 합니다. 기존 사용자 계정에 안전하게 매핑할 수 있는지도 확인합니다. 별도 API가 필요하더라도 기존 데이터베이스에 대한 접근은 검증된 서버 계층을 거쳐야 합니다.

기록은 웹의 `version: 1`, 영구 문항 ID, `progress`·`attempts`·`bookmarks` 형식을 유지합니다. 앱 체크포인트는 `mobileSession`에 별도로 보관하고, 가져온 웹의 session·mock 등 다른 필드는 그대로 내보냅니다. 웹사이트로 가져갈 때 앱 체크포인트는 이어지지 않습니다. 채점 버전이 달라진 앱 체크포인트는 재개를 막고 기존 학습 이력은 유지합니다.

현재는 **기기 저장 게스트 모드**입니다. 별도 SQLite 메타데이터에 guest ID를 보관하며 백업에서 다른 기기의 ID를 가져오지 않습니다. SQLite schema 1→2 업그레이드는 기존 기록을 유지합니다. 향후 로그인 시 사용할 중복 제거·설정/북마크 수정 시각·충돌 검사의 병합 로직과 계정 업로드 계획 생성을 구현했습니다. 실제 로그인·서버 업로드는 아직 실행하지 않으며, 연결 순서는 [게스트·계정 병합 안내](ACCOUNT_MERGE.md)를 참고하세요.

## 출시 전에 남은 작업

- 웹의 시간제 모의고사, 필기·형광펜, 순공 타이머 등은 아직 Flutter에 이식하지 않았습니다.
- Android·iOS 실기기의 비행기 모드·강제 종료·버전 업데이트·백업 파일 선택/공유·접근성 검증이 필요합니다.
- 전 문항 수식·도면의 모바일 시각 검수와 자체 해설 전문 감수는 별개이며 완료하지 않았습니다.
- Android 표시 이름은 `스마트 기출`, Application ID·namespace는 소유자가 확정한 `kr.smartgichul.app`입니다. iOS 표시 이름도 같으며 기존 Bundle ID `kr.gongbu.gongbuMobile`은 유지합니다.
- 정식 아이콘·스플래시·개인정보처리방침·지원 URL·스크린샷·연령 등급·콘텐츠 이용 권한 검토를 준비합니다. 현재 기본 Flutter 런처 아이콘은 출시용이 아닙니다.
- 한능검 자료의 상업 이용 권한은 미확인 상태입니다. 무료/유료 배포 범위에 대한 확인 없이 상업 이용 가능으로 표시하지 않습니다.
- Google Play 제출용 AAB는 아래 서명 빌드 절차로 준비합니다. Play Console 실제 업로드·출시 상태는 콘솔에서 별도로 확인합니다. Apple 개발자 팀·스토어 서명·심사는 아직 진행하지 않았습니다. 테스트 APK·시뮬레이터 앱은 스토어 제출물이 아닙니다.

기존 Sites 배포는 웹사이트 배포입니다. Flutter 설치 앱의 업데이트는 별도로 빌드하고 각 스토어에 제출합니다.


## 로컬 서명 APK 및 향후 스토어 제출 참고

무료 앱 `스마트 기출` / Android App ID `kr.smartgichul.app`로 준비합니다. 현재 버전은 광고·결제 SDK와 로그인·자동 업로드 기능이 없습니다. 기본 런처 아이콘은 임시이므로 정식 공개 전 별도 확정이 필요합니다.

macOS에서는 저장소 루트에서 Flutter SDK를 PATH에 넣고 JDK 17의 `JAVA_HOME`, Android SDK 경로를 설정한 뒤 실행합니다.

```sh
npm run mobile:content
python3 scripts/android-release.py
```

현재 로컬 서명 APK는 루트에서 `npm run mobile:apk`로 빌드합니다. 키가 없으면 새로 만들지 않습니다. `npm run mobile:apk:check`로 실제 번들의 문항·이미지 무결성을 검사합니다. 웹 다운로드와 스토어는 갱신하지 않습니다. 같은 업로드 키를 사용하고 Android `apksigner`로 서명을 확인합니다. 이 파일은 Play App Signing의 배포 키로 다시 서명된 스토어 버전과 서명이 다르므로 설치 경로를 바꿀 때 기존 앱을 삭제해야 합니다. 학습 기록을 먼저 JSON으로 백업합니다. Play 자동 보호를 변조하거나 해제하지 않으며 앱 원본을 정상 릴리스 빌드합니다.

이 도구는 macOS 로그인 키체인의 서비스 `Smart Gichul Android upload signing`, 계정 `kr.smartgichul.app`에 업로드 키와 암호를 보관합니다. 기존 항목을 덮어쓰지 않으며, 읽기 오류 시 새 키를 만들지 않습니다. 최초 생성 후 키체인에서 다시 읽어 검증하고, 이후 빌드는 같은 키를 사용합니다. 키체인 접근 권한이 필요하며 이 Mac을 교체하기 전에 키체인의 해당 항목을 안전한 별도 보관소로 이전해야 합니다. 인증 값을 대화·로그·Git에 붙여 넣지 않습니다.

Gradle용 키 파일은 `.deployment/play/signing-*/`에 소유자만 읽는 임시 파일로 만들고 작업 종료 시 정리합니다. 암호는 자식 프로세스 환경으로만 전달하며 `key.properties`에 쓰지 않습니다. 공개 업로드 인증서는 `.deployment/play/upload-certificate.pem`, 결과물은 `mobile/build/app/outputs/bundle/release/app-release.aab`입니다. 빌드 후 JDK `jarsigner`로 AAB 서명을 확인합니다. 사용자 학습 기록은 포함하지 않습니다.

다른 OS·CI에서는 보안 저장소에서 아래 환경변수를 주입한 뒤 `mobile/`에서 `flutter build appbundle --release`를 실행할 수 있습니다.

- `SMART_GICHUL_UPLOAD_STORE`: PKCS12 업로드 키 저장소의 절대 경로
- `SMART_GICHUL_UPLOAD_PASSWORD`: 키 저장소·개인 키 암호
- `SMART_GICHUL_UPLOAD_ALIAS`: 선택 사항, 기본값 `upload`

업로드 서명이 없으면 릴리스 빌드는 실패하며 디버그 키로 대체하지 않습니다. Play App Signing의 배포 서명 키와 이 로컬 업로드 키는 별도로 관리합니다. App ID 변경으로 기존 개발용 패키지와 별도로 설치되므로, 기존 개발용 앱의 기록은 JSON 백업으로 옮깁니다.

제37회2차는 중개사법40개·공법40개·공시법/세법39개로 총119/120문항을 수록합니다. 공시법/세법24번은 공식 최종정답③을 보존하되 임차권 가압류에 관한 해설 근거 검토를 보류해 미수록입니다. 전문감수·현행법 전체검토는 미완료입니다. 두 세무계산 문제는 원문 표를 텍스트 셀로 보존합니다. APK에는 반영하지 않았습니다.
