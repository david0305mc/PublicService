# 앱 전용 콘텐츠

사용자 최신 지시: APK/AAB 빌드·서명·검증·교체는 중단한다. 앱 콘텐츠/소스 구현·테스트·GitHub 반영은 계속한다. 아래 APK 안내는 과거 기록 또는 명시 요청 시 참고용이며 현재 완료 조건이 아니다.


웹은 Sites27 / 콘텐츠 `434bd517801b0c9aacdd`로 고정한다. 이 폴더와 앱 생성 도구는 웹 색인·청크·UI·다운로드·Worker/D1을 수정하지 않는다. `mobile:web:check`는 고정된 4,290파일의 SHA-256을 확인한다. 웹 생성/빌드/Sites 배포는 앱 콘텐츠 갱신 과정에 포함하지 않는다.

## 현재 수록

앱 소스 콘텐츠 `mobile-b294f639ce8cc886cea1`: 공식4,360+예제36=4,396문항, 이미지439개/6,973,530B. 공인중개사37회1차80개(학개론40·민법40), 2차 중개사법40개, 한능검 심화100개, 공무원4,140개다. 2차120개 최종키는 대조했으며 공법40개·공시법/세법40개는 원문/해설/법령·서식 검토 대기다. 중개사법은 원문·최종키·출제 당시 법령/판례·서식을 자체 확인하고40개 핵심해설·200개 선지설명을 보유한다. 과목40개 자체 검토와 전체1교시80개 검토를 구별한다. 전문감수·현행 법령 전체 재검토는 미완료다. 시간제 통합 모의고사는 앱에 아직 구현하지 않았다.

기존4,332문항의 ID·채점 버전은 유지한다. 기존 공인중개사56개는 `verification.paperReviewStatus=partial-review-pending` 제거에 따른 메타데이터 변경으로 내용 버전만1 증가했다. 본문·선지·정답·기존 해설은 유지한다. 앱용 원장에 그 변경과 신규24개를 기록하며 웹 원장은 수정하지 않는다.

## 파일과 추가 방법

|파일|역할|
|---|---|
|`web-freeze.json`|웹 기준 버전·파일 SHA. 앱 수정에 맞춰 느슨하게 재생성하지 않는다.|
|`catalog.json`|앱 과목·단원·직렬·시험 프로필·시행 규칙. 과목/단원 ID는 보존한다.|
|`questions.json`|검토가 끝난 앱 신규 문항. `publishReady:true`가 필수이며 후보를 넣지 않는다. 공식 문항은 원본/최종키 SHA와 실제 대조 표시가 필요하다.|
|`patches.json`|기존 문항의 앱 전용 수정. ID·사유·정확한 `expectedSourceHash`·허용 수정 필드를 기록한다. 오래된 원본 해시이면 생성이 중단된다.|
|`realtor-papers.json`|공인중개사 원본·공식키·검토 파일·명시적인 수록 번호 목록.|
|`reviews/`|앱 자체 검토·근거 URL/SHA·보류 사유. 기존 웹 검토본을 덮어쓰지 않는다.|
|`realtor-bank.json` / `realtor-assets.json`|원본 검증 후 생성하는 앱 공인중개사 저작 데이터/이미지 원장.|
|`assets.json` / `images/`|다른 시험 등의 앱 전용 승인 이미지 원장/실제 WebP. 경로는 `images/...webp`이며 SHA·바이트·원본SHA·검토일을 기록한다.|
|`ledger.json` / `history.json`|앱 내용/채점 버전과 변경 원장. 삭제·임의 초기화하지 않는다.|

읽기 전용 기존 저작 데이터(`src/data.js`와 연결된 원문/자체해설·기존 패치)는 초기 기준으로 재사용한다. 웹의 생성 색인이나 `public/content` 청크를 앱 생성 입력으로 읽지 않는다. 신규 과목은 앱 catalog에 등록한 뒤 검토 완료 문항을 questions에 추가한다. 기존 문제 수정은 app patches를 사용한다. 별도 시험 전용 가공기가 생기면 앱 폴더에만 출력하도록 연결한다. 공통과목을 직렬마다 복제하지 않는다.

공식 문제에는 출제연도·시행처·책형(미표기면 생성 금지)·번호·출처URL·최종정답URL·원본/정답SHA·원문 위치를 보존한다. 미확인 법령·판례·해설은 `publishReady`로 승인하지 않는다. 전문감수·현행 전체 검토는 실제 완료할 때만 표시한다.

## 생성·이미지·검증

```sh
npm run mobile:realtor
npm run mobile:content
npm run mobile:realtor:check
npm run mobile:content:check
npm run mobile:web:check
npm run mobile:validate
npm run mobile:apk
npm run mobile:apk:check
```

공인중개사 변환기는 기존 원본 PDF에서 명시한 쪽/영역만3배 렌더링하여 무손실 WebP로 저장하고 원본 픽셀을 대조한다. 기존 웹과 같은 이미지는 읽기 전용 재사용하고 새로운 이미지는 여기 images에 저장한다. 수치/도면을 재작성하지 않는다. 새 시험의 사진은 가독성 검토를 거쳐 WebP 손실압축을 선택할 수 있으나 수식·선화는 무손실 우선이다. 단순표는 구조화 텍스트/표로, 이미지 삽입 위치는 media의 target·optionIndex·afterParagraph로 기록한다. 원본 PDF는 Git 제외 data/originals에 보존하며 앱에 넣지 않는다.

생성물은 Git 제외 `mobile/assets/bank/`에만 만들어진다. 새 PC에서는 npm/Python/Flutter 환경을 준비하고 mobile:content를 먼저 실행한다. 원본 재검증에는 별도 보관한 PDF도 필요하다. APK는 로컬 경로에만 생성하며 기존 키를 사용한다. 소스의 GitHub 푸시는 사이트나 공개 APK의 배포가 아니다. 자동 예약/지속 작업을 만들지 않는다.

제37회2차 검토 묶음은 `reviews/2026-stage2-*.json`에서 보존한다. `.venv/bin/python scripts/prepare-mobile-realtor-stage2.py --check`가 원본/법령SHA·최종키·보류번호를 검증한다. 쓰기 모드로 앱 `questions.json`만 생성하고, 기존1차80개와 다른 앱 추가문항은 유지한다.
