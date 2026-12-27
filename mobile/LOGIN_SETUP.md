# Google·Apple 로그인 연결 준비

현재는 선택 화면만 구현했다. Google·Apple 버튼은 **연결 준비 중** 안내를 표시하고 인증·사용자 정보 수집·서버 전송을 하지 않는다. 게스트는 즉시 학습하며 선택은 기기 메타데이터에만 저장한다. 마이페이지에서 선택 화면을 다시 열 수 있다. 기존 SQLite 스키마2·문항·백업·기록은 유지한다.

## 현재 앱 식별자

|구분|값|
|---|---|
|Android 앱 이름|스마트 기출|
|Android Package name|`kr.smartgichul.app`|
|iOS Bundle ID|`kr.gongbu.gongbuMobile`|

Android와 iOS 식별자는 서로 다르다. 이 문서 작업에서 기존 식별자를 바꾸지 않는다.

## Google 발급 순서

1. [Google Cloud Console](https://console.cloud.google.com/)에서 소유할 프로젝트를 선택하거나 생성한다.
2. **Google Auth platform → Branding**에서 앱 이름 `스마트 기출`, 지원 이메일·개발자 연락처를 설정한다. 출시용 개인정보처리방침·서비스 도메인은 실제 운영할 주소로 준비한다.
3. **Audience**에서 일반 이용자 대상이면 External을 선택한다. 테스트 단계에는 사용할 Google 계정을 Test users에 추가한다. 출시 시 게시/검증 요구사항은 콘솔에서 별도 확인한다.
4. **Clients → Create client → Android**를 선택한다. Package name에 `kr.smartgichul.app`, SHA-1에 설치할 앱의 **서명 인증서 SHA-1**을 넣는다. SHA-256과 혼동하지 않는다. 디버그·직접 배포 APK·Play 배포는 인증서가 다를 수 있으므로 필요한 패키지/인증서 조합별 클라이언트를 등록한다. Play App Signing 사용 시 Play Console의 App integrity/App signing에 있는 **앱 서명 인증서**를 사용한다. 업로드 인증서와 구분한다. 이 작업을 위해 기존 키를 교체하거나 APK를 빌드할 필요는 없다.
5. **Create client → Web application**도 만든다. Flutter의 서버용 ID 토큰 요청에 사용할 Web Client ID이며, 통상 `...apps.googleusercontent.com` 형태다. 현재 네이티브 로그인용 준비이므로 기존 Sites 주소나 미구현 콜백을 임의로 Redirect URI에 넣지 않는다. 실제 SDK/서버 연동 방식에 필요한 주소를 확정한 후 등록한다.
6. iOS Google 로그인도 제공하므로 **Create client → iOS**에서 Bundle ID `kr.gongbu.gongbuMobile`을 등록한다. iOS Client ID와 URL Scheme 설정용 reversed Client ID를 보관한다. 실제 URL Scheme/SDK 연결은 후속 작업이다.
7. 기본 로그인에는 OpenID/이메일/프로필 범위만 사용하도록 검토하고 Drive·연락처 등 불필요한 API 권한은 요청하지 않는다.

전달할 공개 값: **Android Client ID, 서버용 Web Client ID, iOS Client ID/reversed Client ID**. Client Secret이나 사용자 ID 토큰은 채팅·앱 소스에 넣지 않는다. 실제 서명 키나 암호를 보내지 않는다.

공식 안내: [클라이언트 생성](https://developers.google.com/workspace/guides/create-credentials), [Android Google 로그인 설정](https://codelabs.developers.google.com/sign-in-with-google-android), [서버 ID 토큰 검증](https://developers.google.com/identity/sign-in/android/backend-auth).

## Apple 발급 순서

1. [Apple Developer](https://developer.apple.com/account/)에서 사용할 개발자 팀을 선택한다. 해당 팀에서 Sign in with Apple 설정을 사용할 수 있어야 한다.
2. **Certificates, Identifiers & Profiles → Identifiers → App IDs**에서 `kr.gongbu.gongbuMobile`을 찾거나 해당 Bundle ID로 Explicit App ID를 등록한다.
3. 해당 App ID의 **Sign in with Apple** 기능을 켜고 Primary App ID로 구성한다. 실제 앱 연결 시 Xcode의 **Runner → Signing & Capabilities → + Capability → Sign in with Apple**도 추가한다. 이번 화면 작업에서는 서명/entitlement를 변경하지 않는다.
4. **iOS 네이티브 Apple 로그인**에서는 이 Bundle ID가 client identifier/audience다. Google처럼 별도의 무작위 Client ID를 발급받는 형태가 아니다.
5. **Android에서도 Apple 로그인**을 제공하려면 **Identifiers → + → Services IDs**에서 고유한 Services ID를 만든다. 예를 들어 본인이 관리하는 식별자 체계에 맞는 값을 정하되 예시 값을 실제 등록 완료 값으로 사용하지 않는다. Sign in with Apple을 켜고 위 Primary App ID와 연결한다.
6. Services ID의 웹 인증 설정에 **실제로 구현할 인증 콜백의 도메인·정확한 HTTPS Return URL**을 등록한다. 현재 서버에 Apple 콜백/인증 코드 교환이 구현돼 있지 않으므로 기존 웹이나 Worker의 루트 주소를 임의 등록하지 않는다. Android의 앱 복귀 경로와 서버 콜백을 설계한 후 확정한다.
7. 인증 코드 교환에 필요한 경우 **Keys → + → Sign in with Apple**에서 관련 키를 만든다. Team ID·Key ID는 식별자이고, 내려받는 `.p8` 개인 키는 서버용 비밀이다. 개인 키는 앱·Git·문서·채팅에 넣지 말고 별도 안전한 보관소에 보관한다. 다운로드·보관은 소유자가 직접 수행한다.

전달할 공개 값: **Team ID, 확정 Bundle ID, Android용 Services ID**, 이후 확정한 Return URL. 개인 키·Client Secret·사용자 토큰은 전달하지 않는다.

공식 안내: [App ID 기능 활성화](https://developer.apple.com/help/account/identifiers/enable-app-capabilities/), [Services ID와 웹 설정](https://developer.apple.com/help/account/capabilities/configure-sign-in-with-apple-for-the-web/), [다른 플랫폼 환경 설정](https://developer.apple.com/documentation/signinwithapple/configuring-your-environment-for-sign-in-with-apple).

## 실제 인증 연결은 다음 단계

이 화면의 게스트 선택 저장은 인증된 로그인 세션이 아니다. Client ID 입력만으로 로그인·백업·동기화가 활성화되지 않는다. Google/Apple SDK, iOS URL Scheme/capability, Android Apple 웹 콜백, 서버의 토큰 검증·계정 삭제·동기화를 별도로 연결해야 한다. 현재 웹/Worker/D1/인증은 고정 범위이므로 변경하지 않았다.

실제 연결 시 [ACCOUNT_MERGE.md](ACCOUNT_MERGE.md)의 동의·계정 격리·중복 전송/충돌 처리 절차를 적용한다. 이메일 일치만으로 Google·Apple 계정을 합치지 않는다. 학습용 게스트 기록을 지우거나 로그인 성공으로 표시하는 가짜 인증은 제공하지 않는다.

## 이번 화면 작업 검증 (2026-12-27)

Flutter analyze 오류0, Flutter65개(로그인 선택/복귀/재실행/저장 실패/큰 글자 포함), 앱 콘텐츠 Node7개, Python82개와 JS112파일 구문 검사 통과. 앱4659문항·이미지439개의 무결성과 웹4290파일 고정 검사를 통과했다. 실제 OAuth 계정 인증·기기 수동 터치는 미검증이며 APK/AAB 작업·서명 접근·웹/서버 배포는 실행하지 않았다. 다른 작업의 공인중개사 검토 자료는 이번 변경에 포함하지 않는다.
