# 스마트 기출 iOS 내부 테스트

[Actions에서 iOS TestFlight (manual) 열기](https://github.com/david0305mc/PublicService/actions/workflows/ios-testflight.yml) → Run workflow → main → Run workflow.

실행하면 콘텐츠 검사, Flutter 분석과 테스트, 배포 서명, IPA 검사, Apple 서버 검증과 업로드가 차례로 진행된다. push, PR, 예약 실행은 없다. 업로드를 원하지 않으면 기존 iOS unsigned (manual)을 사용한다.

- 앱은 `app.david.smartstudy`이다. iOS 버전은 App Store Connect에 맞춘 1.0이고 빌드 번호는 (100 + 실행 번호).시도 번호다. 첫 실행은 101.1이고 같은 실행을 다시 시도하면 101.2가 된다. App Store Connect 버전 변경 시 워크플로와 검증 스크립트의 버전을 함께 변경한다.
- Xcode 내보내기에서 `testFlightInternalTestingOnly`를 활성화한다. 이 빌드는 내부 테스트 전용이며 외부 테스터 배포와 스토어 심사 제출에 사용할 수 없다.
- 업로드 성공 후 [App Store Connect](https://appstoreconnect.apple.com/apps/6855381259)에서 TestFlight 처리 결과, 수출 규정 질문, 내부 그룹의 빌드 이용 여부를 확인한다. 이 작업은 질문에 답변하거나 테스터를 초대하지 않는다. 기존 그룹의 자동 배포 설정은 유지된다.
- IPA와 키를 Actions 아티팩트에 올리지 않는다. 서명용 키체인은 일회성 macOS 러너에만 만든다. 저장소에 인증서, 프로파일, 개인 키, 암호를 커밋하지 않는다.

## Repository secrets

- IOS_CERTIFICATE_BASE64는 개인 키가 포함된 Apple Distribution P12 파일 전체의 Base64이고 IOS_CERTIFICATE_PASSWORD는 내보내기 암호 원문이다.
- IOS_PROVISIONING_PROFILE_BASE64는 Apple 로그인 권한을 포함한 App Store 프로파일 전체의 Base64이고 IOS_TEAM_ID는 팀 ID 원문이다.
- APP_STORE_CONNECT_KEY_ID와 APP_STORE_CONNECT_ISSUER_ID는 팀 API 키 식별자와 발급자 ID 원문이다. APP_STORE_CONNECT_PRIVATE_KEY_BASE64에는 해당 키의 원본 p8 파일 전체를 Base64로 한 번 인코딩해 넣는다.
- 인증서 갱신 시 연결된 프로파일도 갱신한다. Apple 전송 단계에서 오류가 나면 같은 빌드가 이미 처리 중인지 먼저 확인한다. 로그에 비밀 값을 출력하지 않는다.
