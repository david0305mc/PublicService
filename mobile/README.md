# 공:부 Flutter 앱

기존 웹과 **같은 Git 저장소**의 `mobile/`에서 Android·iOS 앱을 개발합니다. 웹 소스는 루트에 유지하고 앱 화면·저장소는 Dart로 구현합니다. WebView 앱이 아니며 문항의 HTML/MathML은 Flutter 위젯으로 표시합니다.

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

- 전체 공개 기출·예제 3,946문항과 승인 이미지 327개를 설치 번들에 포함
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
# 루트에서: 웹 콘텐츠 수정 후 동일한 공개 자료로 앱 자산 재생성
npm run content:generate
npm run mobile:content
npm run mobile:content:check

cd mobile
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --simulator --debug --no-codesign
```

`scripts/export-mobile.mjs`가 기존 `contentManifest`에 등록된 파일의 SHA-256·크기를 확인하고 공개 문항과 승인된 이미지만 `mobile/assets/bank/`에 생성합니다. 원본 자료, 검수 대기 자료, 관리자 API, 로그인 정보, 사용자 기록은 내보내지 않습니다. 생성 자산은 중복 커밋하지 않으며 CI·새 체크아웃에서는 **먼저 `npm run mobile:content`**를 실행합니다. `pubspec.yaml`의 생성 구역은 이미지 하위 폴더 등록용이므로 직접 편집하지 않습니다.

`pubspec.lock`은 앱의 의존성을 고정하므로 커밋합니다. `html` 0.15.6 고정은 `flutter_html` 3의 내부 query selector API 호환성 때문입니다. 패키지 갱신 시 문항·수식·도면 테스트를 함께 실행해야 합니다.

## 서버와 기록 호환성

앱 전용 API·D1은 저장소의 [`backend/`](../backend/README.md)에 개발·운영으로 분리했습니다. 운영 API는 `https://gongbu-api.cloudflare-control-room.workers.dev`, 개발 API는 `https://gongbu-api-dev.cloudflare-control-room.workers.dev`입니다. Google·Apple Client ID 발급 전에는 개인 API가 잠겨 있으며, 현재 Flutter 앱에 로그인 화면·자동 동기화는 아직 연결하지 않았습니다.

현재 Worker·D1을 웹에서 그대로 유지합니다. 앱의 첫 버전은 **기기 내 저장 방식**이며 계정 로그인·서버 동기화는 아직 구현하지 않았습니다. 앱은 학습 기록을 서버로 자동 전송하지 않습니다.

기존 `/api/progress`는 Sites가 주입하는 `oai-authenticated-user-id`와 동일 출처 검증에 의존합니다. Flutter가 임의로 이 헤더를 보내거나 웹 인증 검사를 제거하는 방식으로 연결하면 안 됩니다. 앱 동기화를 추가할 때는 먼저 Sites의 지원 범위를 확인하고, 검증 가능한 모바일 로그인·토큰 수명·철회·사용자 ID 매핑·충돌 처리·계정 삭제를 설계해야 합니다. 기존 사용자 계정에 안전하게 매핑할 수 있는지도 확인합니다. 별도 API가 필요하더라도 기존 데이터베이스에 대한 접근은 검증된 서버 계층을 거쳐야 합니다.

기록은 웹의 `version: 1`, 영구 문항 ID, `progress`·`attempts`·`bookmarks` 형식을 유지합니다. 앱 체크포인트는 `mobileSession`에 별도로 보관하고, 가져온 웹의 session·mock 등 다른 필드는 그대로 내보냅니다. 웹사이트로 가져갈 때 앱 체크포인트는 이어지지 않습니다. 채점 버전이 달라진 앱 체크포인트는 재개를 막고 기존 학습 이력은 유지합니다.

현재는 **기기 저장 게스트 모드**입니다. 별도 SQLite 메타데이터에 guest ID를 보관하며 백업에서 다른 기기의 ID를 가져오지 않습니다. SQLite schema 1→2 업그레이드는 기존 기록을 유지합니다. 향후 로그인 시 사용할 중복 제거·설정/북마크 수정 시각·충돌 검사의 병합 로직과 계정 업로드 계획 생성을 구현했습니다. 실제 로그인·서버 업로드는 아직 실행하지 않으며, 연결 순서는 [게스트·계정 병합 안내](ACCOUNT_MERGE.md)를 참고하세요.

## 출시 전에 남은 작업

- 웹의 시간제 모의고사, 필기·형광펜, 순공 타이머 등은 아직 Flutter에 이식하지 않았습니다.
- Android·iOS 실기기의 비행기 모드·강제 종료·버전 업데이트·백업 파일 선택/공유·접근성 검증이 필요합니다.
- 전 문항 수식·도면의 모바일 시각 검수와 자체 해설 전문 감수는 별개이며 완료하지 않았습니다.
- 현재 앱 식별자는 Android `kr.gongbu.gongbu_mobile`, iOS `kr.gongbu.gongbuMobile`입니다. 스토어 등록 전에 소유자가 최종 식별자를 확정합니다.
- 정식 아이콘·스플래시·개인정보처리방침·지원 URL·스크린샷·연령 등급·콘텐츠 이용 권한 검토를 준비합니다. 현재 기본 Flutter 런처 아이콘은 출시용이 아닙니다.
- 한능검 자료의 상업 이용 권한은 미확인 상태입니다. 무료/유료 배포 범위에 대한 확인 없이 상업 이용 가능으로 표시하지 않습니다.
- Google Play 업로드 키·Apple 개발자 팀·서명·스토어 계정 설정과 심사는 아직 진행하지 않았습니다. 테스트 APK·시뮬레이터 앱은 스토어 제출물이 아닙니다.

기존 Sites 배포는 웹사이트 배포입니다. Flutter 설치 앱의 업데이트는 별도로 빌드하고 각 스토어에 제출합니다.
