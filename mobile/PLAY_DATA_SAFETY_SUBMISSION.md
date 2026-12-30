# Play Console 입력안과 최종 확정에 필요한 근거

## 동기화 버전 답변 (2026-12-30 저장, 검토 제출 전)

Play Console에 아래 답변을 저장했다. 비공개 테스트 등 다른 변경사항과 함께 ‘검토를 위해 제출되지 않음’ 상태다. 아래쪽의 2026-12-28 내용은 동기화가 없던 때의 기록이다.

| 항목 | 답변 |
| --- | --- |
| 계정 생성 방법 | OAuth. 삭제 주소는 `delete-account.html` |
| 전송 중 암호화 | 예(기존 답변 유지) |
| 이름, 이메일 주소 | 수집, 임시 처리, 선택사항. 앱 기능·계정 관리. ID 토큰에 들어 있어 서버로 전송되지만 저장하지 않는다 |
| 사용자 ID | 수집, 저장, 선택사항. 앱 기능·계정 관리 |
| 기타 정보(한국사 자격 보유 여부) | 수집, 저장, 선택사항. 앱 기능 |
| 기타 작업(복습 상태·포인트·즐겨찾기·설정·모의고사 점수) | 수집, 저장, 선택사항. 앱 기능 |
| 진단 | 기존 답변(수집·공유, 애널리틱스)을 바꾸지 않았다 |
| 공유 | 새 항목은 모두 아니요. Cloudflare는 운영자를 대신해 처리하는 업체다 |
| 계정을 지우지 않고 일부 데이터 삭제 | 답하지 않음(선택 문항). 서버 기록의 일부만 골라 지우는 창구가 없다 |

구매 내역은 기존 저장 답변대로 선택하지 않은 상태를 유지했다. 아래 2026-12-28 검토에서는 신고하는 방향이었으므로 제출 전에 다시 정한다.

확인일: 2026-12-28. 앱: 스마트 기출 / `kr.smartgichul.app`, 최신 소스 `0.3.2+5`.

**상태: 제출용 최종본 미확정.** 아래 ‘확인된 입력’은 현재 코드에서 판단할 수 있는 범위이다. SDK 전체 데이터 유형·공유·전송 보안·일시 처리 답변을 포함한 설문 전체를 최종 확정하거나 제출한 것은 아니다. SDK 제공자 자료에 없는 항목을 ‘없음’으로 채우거나, 근거 없이 모두 수집한다고 과다 신고하지 않는다.

## Google Play 지원 접수

사용자의 명시적인 전송 승인 후 2026-12-28 Play Console에서 스마트 기출을 선택하고 ‘Google Play 정책 → 정책 문제에 관한 질문이 있음’으로 아래 문의를 제출했다. 버전별 명세 대신 일반 기준만 제시한 AI 추천을 확인한 뒤 ‘아니요, 지원 티켓 만들기’를 통해 담당자 티켓을 생성했다. AI 추천은 SDK 명세나 담당자 확인으로 간주하지 않는다.

화면에서 ‘티켓이 제출되었습니다’, ‘대기 중’, ‘케이스 ID 대기 중’을 확인했다. 답변은 이메일로 안내되며 화면의 예상 안내는 영업일 기준2일 이내(일부 더 소요 가능)였다. 해당 문의는 데이터 보안 설문 제출이 아니다. 담당자의 버전별 답변이나 권위 있는 명세를 아직 받지 않았으므로 SDK 항목을 확정하지 않았다. 지원 접수에는 앱ID·SDK 버전·호출/처리 구조를 전달했으며 인증 비밀·토큰·실사용자 데이터·APK/AAB를 첨부하지 않았다.

## 확인된 입력

| 설문 항목 | 입력·판단 | 근거·범위 |
| --- | --- | --- |
| 앱에서 사용자 데이터를 수집하거나 공유하는가 | **예** | 적어도 후원 구매 토큰을 Google Play에 전달해 거래를 소비/확인하는 흐름이 있다. 자체 서버가 없다는 이유로 ‘아니요’로 답하지 않는다. 전체 데이터 유형 목록은 아래 확인 필요. |
| 금융 정보 → 구매 내역 | **수집으로 신고하는 방향** | 상품·구매 상태·거래 식별자·구매 토큰을 앱이 접근하고 Play 소비 처리에 사용한다. 현재 거래 처리에 대한 분류 판단이며 전체 Billing SDK 수집 명세를 대체하지 않는다. |
| 위 구매정보의 필수/선택 | **선택** | 후원을 하지 않아도 모든 학습 기능을 이용할 수 있다. SDK 진단 정보 등 다른 데이터 유형에도 이 선택성을 일괄 적용하지 않는다. |
| 위 구매정보의 앱 자체 사용 목적 | **앱 기능** | 후원 거래 처리·미완료 거래 마무리·중복 처리 방지. Google이 별도 목적으로 처리하는 범위는 확인 필요. |
| 학습 기록·답안·즐겨찾기·목표·로컬 식별자 | **현재 로컬 처리 흐름은 수집 신고에서 제외** | 앱/SDK에 의해 해당 학습 데이터가 기기 밖으로 전송되는 코드가 없다. 수동 공유·별도 백업 서비스는 별도 흐름으로 판단한다. |
| 카드번호·계좌번호·결제 비밀번호 | **현재 앱이 직접 수집하는 항목으로 체크하지 않음** | 앱이 접근하지 않고 Google Play 결제 서비스가 직접 처리하는 정보에 해당한다. 이 예외를 앱이 접근하는 구매정보까지 확대하지 않는다. |
| 앱 계정 생성/인증 방식 | **Google OAuth/SSO 제공** | 이메일/비밀번호 자체 가입은 없다. SSO 삭제 경로를 제공하는 방향으로 대응했다. 실제 콘솔의 계정 생성 문항과 서비스 계정 정의에 맞춰 설명한다. |
| 삭제 요청 웹 주소 | **https://david0305mc.github.io/smart-gichul-privacy/delete-account.html** | 이메일 요청·Google 연결 해제·기기 데이터 삭제·백업·Play 주문/환불 구분을 제공한다. URL만으로 실제 요청 처리 운영이 완성되지는 않는다. |
| 독립 보안 검토 | **아니요** | MASA 등 독립 심사를 받지 않았다. 자동 테스트 통과와 구분한다. |
| 개인정보처리방침 URL | **https://david0305mc.github.io/smart-gichul-privacy/** | 공개되어 있으나 운영자 세부정보·문의 보관 기준·시행일이 미확정인 초안이다. 정식 제출 전 최종화 필요. |

## 이번 추가 확인에서 해결되지 않은 질문

GIS `play-services-auth:22.0.0`과 Billing `billing:9.1.0`의 SDK Index 상세 화면을 브라우저에서 직접 펼쳤다. 해당 화면에는 버전·API 수준·권한 감지·ProGuard 정보가 있었으나 데이터 유형·이용 목적·공유·보관·암호화에 관한 전체 명세는 없었다. ‘권한을 찾을 수 없음’도 개인정보 무수집 판정이 아니다.

Google Play services의 core 공개 문서는 base/basement/OSS licenses/tasks에 한정되어 있으며 GIS/googleid/Billing에 대한 무수집 확인으로 사용할 수 없다. Google 일반 개인정보처리방침의 포괄적인 항목을 이 앱 SDK 버전이 모두 수집한다는 근거로 사용해서도 안 된다.

따라서 다음은 아직 최종 체크 불가다.

- Google 로그인 정보 중 이름·이메일·사용자 ID의 앱 수신 외 기기 밖 전송·수집 범위. 연결 해제 시 플러그인이 이메일을 AuthorizationClient에 전달하는 호출까지 확인했으나 서비스 내부 처리 전체는 확인되지 않았다.
- 인증/결제 SDK가 자동으로 전송하는 기기/기타 식별자, 앱 상호작용, 진단 및 접속 정보의 정확한 데이터 유형과 목적.
- 해당 전송이 데이터 보안상의 공유에 해당하는지, 서비스 제공자/사용자 시작 전송 예외가 어느 범위에 적용되는지.
- 데이터 유형별 일시 처리·필수/선택과 전체 수집 전송의 암호화 보장. 메모리 저장, 무료 게스트, HTTPS 외부 링크만으로 이 항목들을 모두 확정할 수 없다.

실기기 관찰은 발생한 전송을 확인하는 보조 근거다. 한 번 관찰하지 못한 전송이 모든 버전/기기/지역에서 없다는 증명은 아니며, Google 서버의 보관 기간도 네트워크 관찰만으로 확정할 수 없다.

## SDK 제공자/Google Play 지원에 확인할 문의문

아래는 전송한 문의의 핵심 내용이다. 실제 티켓에는 한국어 소개, Flutter 플러그인 버전, SDK Index에서 명세를 찾지 못했다는 설명과 담당 SDK 팀으로 전달해 달라는 요청도 포함했다.

> App: Smart Gichul (`kr.smartgichul.app`), Android, Flutter.
>
> We need authoritative, version-specific Google Play Data safety guidance for:
> - `com.google.android.gms:play-services-auth:22.0.0`
> - `com.google.android.libraries.identity.googleid:googleid:1.2.0`
> - `androidx.credentials:credentials:1.6.0` and `credentials-play-services-auth:1.6.0`
> - `com.android.billingclient:billing:9.1.0`
>
> The app uses Credential Manager Google sign-in, lightweight authentication, sign-out and revocation. No extra Drive/Contacts/Gmail scopes or backend token exchange are used. Profile data is used locally. It also supports an optional consumable one-time support purchase, queries unfinished purchases at startup/resume, and consumes completed purchases. Purchase tokens are not stored in our database or sent to our backend. There is no Firebase, advertising, analytics or crash-reporting SDK configured by us.
>
> Please confirm, for these specific APIs/versions: (1) every reportable data type automatically or conditionally collected, including diagnostics/device IDs/app interactions and purchase data; (2) each purpose; (3) whether collection is required or optional and whether it is ephemeral; (4) whether any transfer must be declared as sharing or qualifies for an exception; (5) whether all relevant user data is encrypted in transit; and (6) applicable retention/deletion behavior, or the authoritative disclosure document covering these questions. Please distinguish SDK/library-originated collection from independent processing by the Google Play services/Play Store apps.

## 참고 자료

- [Google Play 데이터 보안 정의·예외](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
- [GIS SDK Index](https://play.google.com/sdks/details/com-google-android-gms-play-services-auth)
- [Billing SDK Index](https://play.google.com/sdks/details/com-android-billingclient-billing)
- [Play services core 문서의 적용 범위](https://developers.google.com/android/guides/play-data-disclosure)
- [앱 코드·정책 상세 검토](PLAY_DATA_SAFETY_REVIEW.md)
