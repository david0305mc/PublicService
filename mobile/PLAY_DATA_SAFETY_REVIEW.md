# Google 로그인·후원 결제·삭제 경로 검토

> **동기화 버전에는 그대로 쓸 수 없다(2026-12-30).** 이 문서는 서버 동기화가 없는 앱 기준이다. 동기화를 켜면 계정 식별자, 학습기록과 점수가 운영자 서버로 전송·저장되므로 ‘학습기록은 수집 신고에서 제외’, ‘서버 회원 DB 없음’ 답변을 바꿔야 한다. 저장 항목은 [방침 초안](PRIVACY_POLICY_DRAFT.md) 2항 ‘나’를 따른다. 바꾼 답변은 [PLAY_DATA_SAFETY_SUBMISSION.md](PLAY_DATA_SAFETY_SUBMISSION.md)에 있다.

검토일: 2026-12-28. 대상: `kr.smartgichul.app`, 최신 앱 소스 `0.3.2+5` 및 잠금 파일. 공개 APK와 내부 테스트 설치본은 최신 소스와 다를 수 있다. 이 문서는 정적 코드·공식 정책 검토 결과이며 실기기 트래픽 측정이나 Play Console 제출 완료를 뜻하지 않는다.

## 1. 확인한 SDK와 호출

| 구성 | 확인한 버전·호출 |
| --- | --- |
| Flutter 로그인 | `google_sign_in 7.2.0`, `google_sign_in_android 7.2.20` |
| Android 인증 | `androidx.credentials:credentials:1.6.0`, `credentials-play-services-auth:1.6.0`, `googleid:1.2.0`, `play-services-auth:22.0.0` |
| Flutter 결제 | `in_app_purchase 3.3.2`, `in_app_purchase_android 0.5.5` |
| Android 결제 | `com.android.billingclient:billing:9.1.0` |
| 로그인 사용 | `initialize(serverClientId: …)`, `attemptLightweightAuthentication()`, `authenticate()`, `signOut()`, `disconnect()` |
| 후원 사용 | 상품 조회, `buyConsumable(autoConsume: false)`, 미완료 구매 조회, 구매 토큰을 이용한 소비/확인 |

실제 로컬 해석 경로는 `mobile/.dart_tool/package_config.json`을 따라 확인했다. Gradle 의존성 선언을 확인했으며 이번 작업에서 새 AAB를 빌드하거나 해석된 최종 릴리스 의존성 그래프를 새로 생성하지 않았다.

## 2. Google 로그인에서 확인한 정보 흐름

Android 플러그인은 Credential Manager가 반환하는 표시 이름·성·이름·이메일·고유 ID·ID 토큰·프로필 사진 URL(제공되는 경우)을 Dart 쪽으로 전달한다. 앱의 `GoogleProfile`은 ID·이메일·표시 이름만 보유하며 ID 토큰이 존재하는지 확인한다. 사진 URL을 표시하거나 이미지를 다운로드하는 앱 코드는 없다. 성·이름의 개별 필드도 앱 모델에서 따로 보관하지 않는다.

앱은 이 정보를 SQLite·학습 백업에 기록하거나 운영자 서버에 전송하지 않는다. 추가 API 접근 권한 요청이나 서버 인증코드 교환은 없으며 Gmail·Drive·연락처 접근 기능은 없다. 플러그인은 연결 해제를 위해 인증한 이메일과 `openid` 범위를 메모리에 보관하고 `disconnect()` 시 revokeAccess와 자격 상태 지우기를 호출한다. 이는 로그아웃과 다르다.

**확인 범위의 한계:** Google 측에서 처리하는 모든 네트워크 요청·접속 로그·진단·식별자·보관 기간은 Flutter 앱 소스만으로 열거할 수 없다. Google의 일반 개인정보처리방침은 기기·접속 정보를 설명하지만 해당 버전·호출의 완전한 데이터 수집 명세는 아니다. SDK Index에서 GIS와 Billing 소유자·라이브러리 정보를 확인했으나 해당 페이지에서 버전별 전체 수집·공유 명세를 확인하지 못했다. 따라서 ‘SDK가 수집하는 정보는 이름·이메일뿐’, ‘SDK 진단 전송 없음’, ‘전부 일시 처리’라고 확정하지 않는다. SDK 제공자 자료 또는 실제 대상 기기의 관찰로 남은 범위를 확인해야 한다.

Google Play services의 base/basement/tasks에 대한 무수집 문서는 GIS/googleid/Billing 전체에 적용되지 않는다. Firebase Auth를 사용하지 않으므로 Firebase Auth 데이터 공개표를 이 앱에 그대로 복사하지 않는다.

## 3. 결제 검토

후원 상품은 `support_usd_1`인 일회성 소모성 상품이며 반복 구매할 수 있다. 자동갱신 구독·학습 권한 지급은 없다. 결제 수단 입력은 Google Play UI에서 이뤄지고 앱은 카드번호·계좌번호·결제 비밀번호를 직접 받지 않는다.

앱은 상품/현지 가격, 구매 상태·구매 ID·구매 확인 데이터(구매 토큰 등)를 전달받고 구매 조회 및 소비에 사용한다. 구매 이벤트의 원본 세부정보는 플러그인 모델에서 접근 가능하다. 앱의 미완료 구매 맵과 완료 중복 판별 집합은 실행 중 메모리에 있으며 SQLite·JSON 백업·운영자 서버에는 저장하지 않는다. 앱 시작과 복귀 때도 구매 조회가 실행되므로 SDK의 모든 데이터 처리를 ‘후원 버튼을 누른 사람만 선택적으로 처리’한다고 가정할 수 없다.

Google의 결제정보 예외는 앱이 접근하지 않는 카드번호 등 결제 서비스가 직접 수집하는 정보에 적용할 수 있다. 이 앱이 실제로 접근하는 구매정보까지 같은 이유로 신고에서 일괄 제외하지 않는다. 구매 토큰이 소비 과정에서 Play로 전달되고, 계정·거래에 연결되는 구매정보의 수집·분류를 검토해야 한다. 소비·중복 방지 후에도 실행 중 완료 집합에 남을 수 있어 Google 서버 보관까지 포함한 ‘일시 처리 예’는 확정할 수 없다.

중복 구매 판별 키를 주문 ID 우선에서 구매 토큰 우선으로 수정했다. 주문 ID가 없거나 동일해도 서로 다른 토큰을 구별하고, 같은 토큰의 이벤트는 한 번 처리한다. 토큰을 로그·학습 데이터에 저장하지 않는다.

다음은 아직 실기기 검증이 필요하다: 라이선스 테스트 상품 조회·승인 대기·취소·소비 실패 후 재시도·앱 재시작·반복 후원. 서버 영수증 검증·환불 추적·검증된 거래 원장은 없다. 현재 유료 권한을 지급하지 않으므로 서버 기능을 임의로 추가하지 않는다. 유료 권한을 도입하면 서버 검증 설계가 필요하다. 실제 과금·상품 가격/판매지역 변경·APK/AAB 배포는 이번 검토 범위에서 실행하지 않았다.

## 4. 계정 삭제 판단과 구현 범위

Google 정책은 앱 계정의 인증 방법에 SSO를 포함하고, 게스트 모드가 있어도 계정 생성 기능이 있으면 삭제 경로를 요구한다. 현재는 운영자 서버 계정이 없지만 지속적인 Google 신원을 로그인 상태로 제공한다. ‘서버 계정 없음’을 근거로 요건 적용 제외를 단정하지 않고 **SSO 계정 관련 삭제 경로를 제공하는 방향**으로 대응한다. 이는 구현에 대한 판단이며 Google의 개별 심사 결과는 아니다.

설정과 시작 화면에 ‘계정·데이터 삭제 요청’ 링크를 추가했다. 공개 웹 리소스는 다음 주소에서 앱 재설치·로그인 없이 접근한다.

`https://david0305mc.github.io/smart-gichul-privacy/delete-account.html`

이 페이지는 David / 스마트 기출을 식별하고 `david0305mc@gmail.com`에 삭제 요청 이메일을 작성할 수 있도록 한다. 이메일은 이용자가 직접 전송한다. 운영자가 보관한 문의·첨부자료 등의 삭제 요청과 Google 연결 해제·기기 데이터·외부 백업 삭제 방법을 구분한다. 존재하지 않는 서버 회원 DB를 삭제했다고 주장하거나 원격으로 기기 기록을 지운다고 안내하지 않는다.

Google 연결 해제는 Google 계정 자체 삭제가 아니다. 학습기록은 기존대로 유지된다. 전체 기기 데이터는 Android 설정에서 앱 데이터/저장공간 삭제로 지우며, JSON 사본·기기 백업은 별도로 관리한다. Google Play 주문·거래 기록은 앱 데이터 삭제/연결 해제로 지워지지 않으며 환불도 자동 발생하지 않는다. 운영자가 실제 보관하는 문의 등의 보관 기간·처리 기준은 확정 전이고 공개 방침도 여전히 초안이다. 삭제 요청 URL을 제공하는 것만으로 운영자의 실제 요청 처리와 정책 준수 전체가 자동 완성되지는 않는다.

## 5. Play Console 답변 초안

| 질문·항목 | 현재 답변·처리 방향 |
| --- | --- |
| 수집/공유 여부 총괄 | 로그인·결제 SDK가 있으므로 ‘아니요’ 일괄 확정 불가. 구매 토큰 전송 및 SDK별 범위를 포함해 최종 신고 목록을 확정한다. |
| 학습기록·목표·로컬 식별자 | 기기에만 저장하는 현재 흐름은 수집 신고에서 제외 가능. 향후 서버 동기화 시 재검토. |
| 이름·이메일·사용자 ID | Google에서 앱으로 반환된 정보와 앱/SDK에서 기기 밖으로 전송하는 정보를 구별한다. 앱 수신만으로 수집 체크를 결정하지 않는다. 수집으로 확정된 로그인 항목은 게스트 사용 가능 시 선택사항, 목적은 실제 인증·계정 관리/앱 기능. |
| 프로필 사진 | SDK가 사진 URL을 반환할 수 있으나 앱이 사진을 업로드·다운로드·표시하지 않는다. URL 수신을 사용자 사진 업로드로 신고하지 않는다. |
| 구매 내역 | 상품·거래 상태·주문·토큰 접근 및 Play 소비 전송 때문에 금융 정보의 구매 내역 분류를 검토한다. 카드번호 예외로 일괄 제외하지 않는다. |
| 사용자 결제 정보(카드·계좌 등) | 앱이 접근하지 않고 Google Play가 직접 처리하는 정보는 공식 결제 서비스 예외 검토 대상. |
| 기기 식별자·진단 정보 | 앱 자체 수집 코드 없음. SDK/Play 서비스의 해당 버전 처리에 대한 추가 확인 없이는 전체 없음으로 확정하지 않는다. |
| 공유 | 사용자가 시작한 파일 공유 예외를 검토한다. Google 제공자라는 이유만으로 모든 전송을 서비스 제공자 예외로 보지 않는다. |
| 필수/선택 | 로그인과 후원 자체는 선택사항. 시작/복귀 시 SDK 구매 조회는 별도로 실행되므로 SDK 항목마다 판단. |
| 일시 처리 | 앱이 메모리에만 보관한다는 이유로 ‘예’ 확정 금지. 요청 이후 보관과 제공자 처리도 확인. |
| 전송 암호화 | 앱 링크는 HTTPS로 제한. 인증·Billing 서비스의 해당 전송 보장을 확인한 뒤 총괄 답변 확정. 로컬 JSON 암호화와 구별. |
| 계정 생성 방식 | 제공하는 Google OAuth/SSO 방식으로 설명. 실제 콘솔 문항에 맞춰 답한다. |
| 삭제 요청 URL | 위 delete-account.html. 공개 리소스·이메일 경로 구현과 운영자의 실제 처리 준비를 함께 확인. |
| 독립 보안 검토 | 아니요. Flutter 테스트나 코드 검토는 MASA 인증이 아님. |
| 방침 URL | https://david0305mc.github.io/smart-gichul-privacy/ — 미확정 운영자·보관 기간·시행일을 채우기 전 초안. |

최종 신고는 Google Play에서 실제 배포 중인 모든 해당 버전의 합집합을 기준으로 한다. 이 문서로 설문을 자동 제출하거나 최종 ‘수집 없음’을 인증하지 않는다.

## 공식 근거

- [데이터 보안 정의·로컬 처리·공유 예외·결제 서비스 예외](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
- [계정 삭제: SSO, 게스트, 이메일 요청 경로](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en)
- [Google 로그인 기본 정보 공유](https://support.google.com/accounts/answer/12921417?hl=en)
- [Google 계정의 연결 관리](https://support.google.com/accounts/answer/13533235?hl=en)
- [Android Credential Manager의 Google 로그인](https://developer.android.com/identity/sign-in/credential-manager-siwg)
- [GIS SDK Index](https://play.google.com/sdks/details/com-google-android-gms-play-services-auth)
- [Billing SDK Index](https://play.google.com/sdks/details/com-android-billingclient-billing)
- [Play services core 문서의 적용 범위](https://developers.google.com/android/guides/play-data-disclosure)
- [구매 토큰 중복 판별·구매 검증 권고](https://developer.android.com/google/play/billing/security)
- [Google 개인정보처리방침](https://policies.google.com/privacy?hl=ko)
