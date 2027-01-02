# Google·Apple 로그인

## iOS 네이티브 로그인 적용 (2027-01-02)

아래 날짜별 준비 기록보다 이 절을 우선한다. iOS에서는 Apple과 게스트를 제공한다. Runner의 Bundle ID는 app.david.smartstudy이며 서명 프로파일에 Sign in with Apple 권한이 필요하다. AuthenticationServices에서 이름과 이메일을 요청하지 않는다. 앱은 state와 nonce, 사용자 식별자를 대조한 뒤 API가 ID 토큰을 검증하고 앱 세션을 발급해야 계정을 연다. Apple ID 토큰은 저장하지 않는다. 복원 시에는 기기 전용 키체인의 앱 세션과 Apple 자격 상태를 확인한다.

iOS는 기본적으로 앱 전용 운영 API를 사용한다. SYNC_API_URL로 대체할 수 있다. Android 빌드 기본값은 유지한다. 개발 서버의 동기화 버전 2에서는 앱의 버전 3 동기화를 검증할 수 없다. 게스트 기록은 기존 동의 절차로만 합친다. 계정 삭제 시 서버 기록 및 앱 세션을 삭제하며 Apple 연결 해제 방법을 안내한다. 인증 코드 교환과 Apple 토큰 자동 철회는 구현하지 않았다. 개인 키는 앱과 저장소에 넣지 않는다.

서명된 iPhone에서 최초 로그인, 취소, 재로그인, 앱 재시작, Apple 설정에서 권한 철회, 계정 전환 및 테스트 계정 삭제를 확인한다.

## 플랫폼별 버튼 표시 검증 (2026-12-27)

Android Google·게스트 / iOS Apple·게스트 표시를 적용했다. 두 플랫폼의 첫 실행에서 다른 제공자 버튼이 없는지, 준비 안내가 가짜 세션을 만들지 않는지, 게스트 진입·재시작 및 작은 화면/큰 글자 접근을 검증했다. 마이페이지도 같은 LoginScreen을 사용한다. Flutter 정적분석과75개 테스트, 앱 콘텐츠 Node8개·Python88개,4,715문항·이미지439개 무결성 및 웹4,290파일 고정 검사를 통과했다. Apple 실제 인증과 실기기 로그인 검증은 미완료이며 APK/AAB·웹/서버 배포는 실행하지 않았다.

Android Google 버튼을 공식 `google_sign_in` 7.2.0 SDK에 연결했다. 첫 실행과 마이페이지에서 Android에는 Google·게스트, iOS에는 Apple·게스트만 표시한다. iOS Apple 버튼은 아직 준비 안내를 표시하며 다른 플랫폼에서는 게스트만 표시한다. Google 연결 시 SDK가 반환한 이름/이메일을 메모리에만 표시하며, 학습 기록은 계속 이 기기에 저장한다. 로그인 설정은 기기 메타데이터에만 저장하고 사용자 토큰·프로필을 학습 JSON이나 백업에 저장하지 않는다. 기존 SQLite 스키마2·문항·백업·기록은 유지한다.

## 확인한 공개 Google 등록값 (2026-12-27)

프로젝트 `smart-gichul`의 클라이언트 목록과 Android 상세 화면을 읽기 전용으로 대조했다. Client Secret은 읽거나 복사하지 않았다.

|종류|공개 값|
|---|---|
|서버용 Web Client ID|`903313117552-9sfj21f6nk395e9tv0p1fvc4t1cq17td.apps.googleusercontent.com`|
|직접설치용 Android Client ID|`903313117552-j3jh4dgaj46do51dkkql5p4f0m0cqd91.apps.googleusercontent.com`|
|등록된 패키지|`kr.smartgichul.app`|
|등록된 공개 인증서 SHA-1|`E4:A6:9C:C2:D1:6D:8F:3D:DF:68:63:C5:A0:02:31:5C:C9:4A:56:71`|

### Play 설치본용 Android 클라이언트 (2026-12-30 등록)

Play는 Android 버전에 따라 다른 인증서로 서명한다. 패키지는 모두 `kr.smartgichul.app`이다. 운영 서버의 `GOOGLE_CLIENT_IDS`에도 넣었다. Play에서 키를 바꾸면 새 지문을 다시 등록하고 서버에도 넣는다.

|대상|SHA-1|Client ID|
|---|---|---|
|Android 16 이하|`BE:B8:B6:03:8E:85:D7:FF:A9:59:B4:F3:96:75:10:4A:AC:7A:55:0A`|`903313117552-nugtsd3b636c0a6vrovs0lbu7f4ov8pn.apps.googleusercontent.com`|
|Android 17 이상(기존 방식)|`24:FA:7C:6C:F8:0F:68:85:E9:34:7E:2A:8A:91:4B:9F:31:61:46:F3`|`903313117552-1su6p1b72cjfrr340qv2uokt3de6far9.apps.googleusercontent.com`|
|Android 17 이상(양자 내성)|`25:83:74:CB:79:2E:B1:B7:81:0A:51:33:F4:AB:2E:1A:E4:2C:51:53`|`903313117552-1rrdel5tsnjv5a658a4iik5bv7r142q7.apps.googleusercontent.com`|

동의 화면은 2026-12-30에 "프로덕션 단계"로 게시했다. 홈페이지와 개인정보처리방침 링크는 모두 `https://david0305mc.github.io/smart-gichul-privacy/`이다. 로고나 민감한 권한을 추가하면 Google 심사가 필요해진다.

`mobile/lib/google_account.dart`가 Web ID를 `serverClientId`로 전달한다. Android ID를 `clientId`에 대신 넣지 않는다. Firebase나 `google-services.json`을 추가하지 않는다. 이 인증서로 서명한 Android 앱이 필요하며, 다른 디버그/Play 배포 인증서는 해당 패키지·SHA-1 조합을 별도 등록해야 한다. 이 작업에서 APK를 빌드하거나 검사하지 않았다.

Google을 선택해 SDK 인증과 로컬 선호 설정 저장이 모두 성공해야 연결 상태를 표시한다. 처음 실행/게스트 선택 시 Google을 자동으로 실행하지 않으며, 직전에 Google을 선택한 경우에만 시작 시 SDK의 경량 인증 복원을 시도한다. 게스트로 전환하거나 로그아웃하면 늦게 도착한 복원 결과를 무시한다. 마이페이지의 Google 로그아웃·연결 해제는 SDK의 signOut/disconnect를 호출하고 기존 학습 기록은 유지한다. 계정이 다르더라도 현재 기록은 **이 기기의 기록**이며 계정 소유 클라우드 기록으로 간주하지 않는다.

iOS에는 Google 버튼을 표시하지 않으며 iOS Google Client ID와 URL scheme은 추가하지 않았다. Apple 인증은 미연결이다. Android Google·게스트 / iOS Apple·게스트로 운영하므로 iOS Google 설정 및 Android Apple 웹 콜백은 현재 범위에 포함하지 않는다. 추후 기기 플랫폼 간 계정 연결은 별도로 설계해야 한다.

## 현재 앱 식별자

|구분|값|
|---|---|
|Android 앱 이름|스마트 기출|
|Android Package name|`app.david.smartstudy`|
|iOS Bundle ID|`app.david.smartstudy`|

### 새 패키지의 Android OAuth (2027-01-02)

- `smart-gichul`에 `app.david.smartstudy` 직접 설치용 클라이언트 `903313117552-6fg7t4r4vmutrggt0v7pc8gp2oug25l4.apps.googleusercontent.com`를 등록했다.
- 직접 설치용 SHA-1은 `E4:A6:9C:C2:D1:6D:8F:3D:DF:68:63:C5:A0:02:31:5C:C9:4A:56:71`이다. SDK에는 기존 Web Client ID를 유지한다.
- 위 Play 인증서는 이전 패키지용이다. 새 앱의 Play 앱 서명 SHA-1을 확인한 뒤 미등록 조합을 추가하고 설치 경로별로 실기기 로그인을 확인한다.
- 동기화를 켜기 전에 운영 서버의 `GOOGLE_CLIENT_IDS`에 새 Android ID를 추가하고 Google 토큰의 `azp` 검증을 확인한다. 이번 변경에는 운영 설정 변경이 포함되지 않는다.

## Google 발급 순서

1. [Google Cloud Console](https://console.cloud.google.com/)에서 소유할 프로젝트를 선택하거나 생성한다.
2. **Google Auth platform → Branding**에서 앱 이름 `스마트 기출`, 지원 이메일·개발자 연락처를 설정한다. 출시용 개인정보처리방침·서비스 도메인은 실제 운영할 주소로 준비한다.
3. **Audience**에서 일반 이용자 대상이면 External을 선택한다. 테스트 단계에는 사용할 Google 계정을 Test users에 추가한다. 출시 시 게시/검증 요구사항은 콘솔에서 별도 확인한다.
4. **Clients → Create client → Android**를 선택한다. Package name에 `app.david.smartstudy`, SHA-1에 설치할 앱의 **서명 인증서 SHA-1**을 넣는다. SHA-256과 혼동하지 않는다. 디버그·직접 배포 APK·Play 배포는 인증서가 다를 수 있으므로 필요한 패키지/인증서 조합별 클라이언트를 등록한다. Play App Signing 사용 시 Play Console의 App integrity/App signing에 있는 **앱 서명 인증서**를 사용한다. 업로드 인증서와 구분한다. 이 작업을 위해 기존 키를 교체하거나 APK를 빌드할 필요는 없다.
5. **Create client → Web application**도 만든다. Flutter의 서버용 ID 토큰 요청에 사용할 Web Client ID이며, 통상 `...apps.googleusercontent.com` 형태다. 현재 네이티브 로그인용 준비이므로 기존 Sites 주소나 미구현 콜백을 임의로 Redirect URI에 넣지 않는다. 실제 SDK/서버 연동 방식에 필요한 주소를 확정한 후 등록한다.
6. iOS에도 Google 로그인을 제공하기로 정하면 **Create client → iOS**에서 Bundle ID `app.david.smartstudy`를 등록한다. iOS Client ID와 URL Scheme 설정용 reversed Client ID를 보관한다. 실제 URL Scheme/SDK 연결은 후속 작업이다. iOS를 Apple·게스트로만 제공한다면 이 단계는 생략한다.
7. 기본 로그인에는 OpenID/이메일/프로필 범위만 사용하도록 검토하고 Drive·연락처 등 불필요한 API 권한은 요청하지 않는다.

전달할 공개 값: **Android Client ID, 서버용 Web Client ID, iOS Client ID/reversed Client ID**. Client Secret이나 사용자 ID 토큰은 채팅·앱 소스에 넣지 않는다. 실제 서명 키나 암호를 보내지 않는다.

공식 안내: [클라이언트 생성](https://developers.google.com/workspace/guides/create-credentials), [Android Google 로그인 설정](https://codelabs.developers.google.com/sign-in-with-google-android), [서버 ID 토큰 검증](https://developers.google.com/identity/sign-in/android/backend-auth).

## Apple 발급 순서

1. [Apple Developer](https://developer.apple.com/account/)에서 사용할 개발자 팀을 선택한다. 해당 팀에서 Sign in with Apple 설정을 사용할 수 있어야 한다.
2. **Certificates, Identifiers & Profiles → Identifiers → App IDs**에서 `app.david.smartstudy`를 찾거나 해당 Bundle ID로 Explicit App ID를 등록한다.
3. 해당 App ID의 **Sign in with Apple** 기능을 켜고 Primary App ID로 구성한다. 실제 앱 연결 시 Xcode의 **Runner → Signing & Capabilities → + Capability → Sign in with Apple**도 추가한다. 이번 화면 작업에서는 서명/entitlement를 변경하지 않는다.
4. **iOS 네이티브 Apple 로그인**에서는 이 Bundle ID가 client identifier/audience다. Google처럼 별도의 무작위 Client ID를 발급받는 형태가 아니다.
5. **Android에서도 Apple 로그인**을 제공하려면 **Identifiers → + → Services IDs**에서 고유한 Services ID를 만든다. 예를 들어 본인이 관리하는 식별자 체계에 맞는 값을 정하되 예시 값을 실제 등록 완료 값으로 사용하지 않는다. Sign in with Apple을 켜고 위 Primary App ID와 연결한다.
6. Services ID의 웹 인증 설정에 **실제로 구현할 인증 콜백의 도메인·정확한 HTTPS Return URL**을 등록한다. 현재 서버에 Apple 콜백/인증 코드 교환이 구현돼 있지 않으므로 기존 웹이나 Worker의 루트 주소를 임의 등록하지 않는다. Android의 앱 복귀 경로와 서버 콜백을 설계한 후 확정한다.
7. 인증 코드 교환에 필요한 경우 **Keys → + → Sign in with Apple**에서 관련 키를 만든다. Team ID·Key ID는 식별자이고, 내려받는 `.p8` 개인 키는 서버용 비밀이다. 개인 키는 앱·Git·문서·채팅에 넣지 말고 별도 안전한 보관소에 보관한다. 다운로드·보관은 소유자가 직접 수행한다.

전달할 공개 값: **Team ID, 확정 Bundle ID, Android용 Services ID**, 이후 확정한 Return URL. 개인 키·Client Secret·사용자 토큰은 전달하지 않는다.

공식 안내: [App ID 기능 활성화](https://developer.apple.com/help/account/identifiers/enable-app-capabilities/), [Services ID와 웹 설정](https://developer.apple.com/help/account/capabilities/configure-sign-in-with-apple-for-the-web/), [다른 플랫폼 환경 설정](https://developer.apple.com/documentation/signinwithapple/configuring-your-environment-for-sign-in-with-apple).

## 서버 계정과 동기화 (2026-12-30)

앱과 서버 소스에 계정 동기화를 구현했다. 개발 서버에만 배포했고 시험용 APK를 빌드해 공식 에뮬레이터에서 실제 Google 로그인과 동기화를 확인했다. 실물 폰은 확인 전이다. 기본 빌드에서는 꺼져 있으며 이전과 같이 기기 저장만 한다.

켜려면 다음이 필요하다.

1. 개발 서버의 `GOOGLE_CLIENT_IDS`에 위 **Web Client ID와 Android Client ID**를 쉼표로 넣고(Android 토큰은 `aud`에 Web ID, `azp`에 Android ID가 들어 있어 둘 다 필요하다. 인증서를 추가 등록하면 그 Android ID도 넣는다) `0002_item_sync.sql`과 새 코드를 배포한다.
2. 앱을 `--dart-define=SYNC_API_URL=https://...`로 빌드한다. `https` 주소만 받는다. 이 Mac에서는 `scripts/android-release.py --require-existing-key --format apk --sync-api-url https://...`를 쓴다.
3. 등록된 서명 인증서로 서명한 Android 앱에서 실제 계정으로 확인한다.

동작 규칙은 [ACCOUNT_MERGE.md](ACCOUNT_MERGE.md)에 있다. 이메일이 같아도 Google·Apple 계정을 합치지 않는다. 가짜 로그인은 테스트에만 둔다.

iOS에는 Apple과 Google 로그인을 모두 넣기로 했다(다음 작업). 위의 iOS 관련 설명은 현재 구현 상태다. iOS 로그인 화면에는 "안드로이드에서도 쓰려면 Google로 로그인하세요"를 안내한다.

## 이전 선택 화면 작업 검증 (2026-12-27)

Flutter analyze 오류0, Flutter65개(로그인 선택/복귀/재실행/저장 실패/큰 글자 포함), 앱 콘텐츠 Node7개, Python82개와 JS112파일 구문 검사 통과. 앱4659문항·이미지439개의 무결성과 웹4290파일 고정 검사를 통과했다. 실제 OAuth 계정 인증·기기 수동 터치는 미검증이며 APK/AAB 작업·서명 접근·웹/서버 배포는 실행하지 않았다. 다른 작업의 공인중개사 검토 자료는 이번 변경에 포함하지 않는다.

## Android Google SDK 연결 검증 (2026-12-27)

Flutter analyze 오류0, Flutter73개, 앱 콘텐츠 Node8개, Python88개와 JS112파일 구문 검사 통과. `mobile:content`와 `mobile:validate`로 앱 콘텐츠·원본/정답/이미지 무결성 및 웹 고정을 확인했다. Google 관련 테스트는 취소/설정 오류·저장 실패 시 롤백·지연 복원과 게스트 선택 충돌·로컬 기록 유지·공식 SDK의 Web ID 전달/인증/로그아웃/철회 호출을 모의 플랫폼으로 검증한다. 실기기 계정 인증은 아직 미검증이다. APK/AAB 빌드·서명·교체 및 웹/Worker/D1/서버 인증 변경·배포는 실행하지 않았다.
