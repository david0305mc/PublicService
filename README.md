# 공:부 — 나의 합격 루틴

현재는 **Flutter 앱만 개발**합니다. 웹은 Sites27/콘텐츠 `434bd517801b0c9aacdd`로 유지하며 사이트 배포·외부 APK 교체는 하지 않습니다. 앱 전용 콘텐츠와 검증 흐름은 [mobile/content/README.md](mobile/content/README.md), 실행·서명 APK 빌드는 [LOCAL_SETUP.md](LOCAL_SETUP.md)를 따릅니다. 앱0.3.0+3은 공식4,320개와 예제36개(공인중개사37회1차80개 포함), 승인 이미지439개를 오프라인으로 제공합니다. 기존 기록·문항 ID를 보존합니다.

Android·iOS용 Flutter 앱은 같은 저장소의 [`mobile/`](mobile/README.md)에 있습니다. 기존 공개 문제·해설·이미지를 공유하며 첫 버전은 오프라인 문제 풀이·복습·기기 내 기록과 웹 백업 가져오기를 지원합니다. 계정 동기화·시간제 모의고사 등은 아직 Flutter에 이식하지 않았습니다.

Flutter는 가입 없이 시작하는 게스트 모드이며, 백업을 현재 기록과 합치거나 교체할 수 있습니다. 향후 Google·Apple 로그인 시 기존 기록을 계정에 합치기 위한 병합 로직도 준비했습니다. 실제 로그인·서버 자동 업로드는 아직 활성화하지 않았습니다.

앱용 Cloudflare Worker API·D1 개발/운영 환경은 [`backend/`](backend/README.md)에서 별도로 관리합니다. 기존 웹 Worker·D1과 분리하며 Google·Apple 로그인 Client ID 설정과 Flutter 자동 동기화 연결은 후속 작업입니다.

공무원·자격시험의 기출 풀이·복습·모의고사·학습 기록을 관리하는 웹앱입니다. 기존 운영 소스와 PC 수집 도구를 통합했습니다. 공무원 공식 기출 3,810문항, 한능검 심화 100문항과 예제 36문항을 제공합니다. 국가직·지방직 2024~2026 일반토목 전문과목 240문항에 수식·도면과 자체 상세 해설을 연결했습니다.

## PC 실행

Node.js 22.13 이상이 필요합니다. Windows·macOS에서 같은 명령을 사용합니다.

```sh
npm ci
npm run dev
```

http://localhost:5173 . 다른 포트는 `npm run dev -- --port 5174`를 사용합니다. 호스트·포트가 바뀌면 브라우저 로컬 저장 공간도 달라집니다. Python 가공 환경과 다른 PC로 옮기는 방법은 [LOCAL_SETUP.md](LOCAL_SETUP.md)를 확인하세요.

## 학습 기능과 데이터

- 과목·회차·출처·연도·단원·풀이 상태별 학습, 오답·즐겨찾기·반복 복습·취약 단원 추천
- 즉시/모아서 채점, 선지 지우기, 실전 모의고사, 시간/점수 통계, D-day·순공 타이머
- 모바일·태블릿, 문제/해설 분할, 펜 필기·형광펜, 다크 모드·오프라인 텍스트 학습
- 브라우저 자동 저장·백업/JSON 파일 복원. 운영 사이트의 선택적 D1 계정 동기화·기기 간 이어 풀기 유지
- 운영 관리자 문항 수정·이력·오류 제보 기능 보존. 로컬 기본 서버에서는 D1 연결 없이 기본 학습 가능

국가직·지방직 9급 2013~2026 기출과 2017년 추가선발 회차, 국가직 7급 2025 행정법·행정학을 포함합니다. 공유 과목을 직렬마다 중복 저장하지 않습니다. 과목별 범위, 선지 해설 및 기존 법령 검토 메타데이터 수는 [COVERAGE.md](COVERAGE.md)를 참고하세요. 단문 핵심 해설과 검수한 상세 해설은 구별합니다. 원문·책형·공식 최종정답 출처를 유지하며 자체 해설은 공식 해설이 아닙니다.

## 과목·문항 데이터 확장

과목·직렬·단원은 `data/curriculum.json`, 연도별 학습 규칙은 `data/exam-rules.json`에서 관리합니다. 기존 문항의 ID를 유지하며 본문·해설은 과목·연도별 분리 파일로 필요한 때 불러옵니다. 수정 후 `npm run content:generate`로 생성물을 갱신하고 함께 커밋합니다. 버전·보정·기록 호환성은 [콘텐츠 관리 안내](data/content/README.md)를 참고하세요. 설정의 ‘자료 수록·검수 현황’에서 실제 데이터 집계를 확인할 수 있습니다.

## 다중 시험과 한능검 심화

학습 설정의 **준비하는 시험 → 한국사능력검정시험 → 심화**를 선택합니다. 기본 시험은 제외했습니다. 제80회(2026-10-17)·제81회(2026-11-28) 공식 100문항을 제공합니다. 회차별 5지선다, 문항별 1~3점·100점, 80분 실전과 학습용 등급 판정을 지원합니다. 2026-10-26·12-07 이의심사 공지와 공식 PDF에서 각각 최종정답·배점을 대조했습니다.

시험별 목표 점수·시험일·직렬/등급과 학습/모의고사 이어 풀기를 보관합니다. 오답·북마크·풀이 결과는 영구 문항 ID로 유지하고 선택 시험 범위로 통계를 집계합니다. 기존 공무원 데이터와 저장 키·D1 연결은 유지합니다. 다른 자격시험은 목록에 ‘자료 준비 중’으로 표시하며 아직 문제를 제공하지 않습니다.

시각 자료 89개 WebP 약 4.76MB를 프로젝트 안에 저장했습니다. 원문과 자체 해설을 구분하며, 핵심 해설 초안과 전체 선지 해설을 100문항 모두 제공합니다. 제81회 6·18·25번 사진 보기 15개는 공식 소장처·역사 자료와 대조했습니다. 전문 감수 완료는 0개입니다. 제80회 45번은 노래 가사를 생략하고 원문의 역사 설명·보기·배점을 유지했습니다. 공식 무료 학습 목적 이용 안내와 약관 확인 내용은 `data/hann-papers.json`에 기록했습니다. 상업 이용 권한 확인은 미완료입니다.

```sh
npm run prepare:hann
npm run content:generate
npm run verify:hann
```

원본 PDF가 없는 PC에서는 [제80회](https://www.historyexam.go.kr/web/qbank/res/5281)·[제81회](https://www.historyexam.go.kr/web/qbank/res/5283) 공식 문제지·정답표를 내려받아 `data/originals/hann/{회차}/questions.pdf`, `answers.pdf`로 보관합니다. 이미 받은 원본은 삭제하지 않습니다. 원본 없이도 포함된 생성 자료로 기본 학습·빌드는 실행됩니다.

## 공식 자료 수집과 검수

```sh
npm run pipeline -- init
npm run collect -- --from-year 2013 --to-year 2026
npm run pipeline -- download data/pipeline/national-2026-download.json
npm run pipeline -- unpack data/originals/downloads/national-2026-data-portal.zip
npm run prepare:civil
npm run publish:civil
npm run verify:civil
npm run review:civil
npm run collect:portal -- --exam all --from-year 2024 --to-year 2025 --download
npm run collect:portal -- --exam local --from-year 2026 --to-year 2026 --download
npm run prepare:civil:series
npm run publish:civil
npm run verify:civil:series
```

인사혁신처가 공공데이터포털에 배포한 국가직·지방직 2024~2026의 공식 HWP·HWPX·PDF 원본을 보관하고 일반토목 두 과목을 학습 등록했습니다. 일반토목 240문항은 원문·도면·공식 최종정답을 대조하고 수식 475개를 오프라인 MathML로 변환하고, 2026 지방직 PDF의 원본 수식 86회 및 도면 27회를 필요한 위치에 삽입합니다. 서비스용 WebP 238개는 합계 약 1.10MB입니다. 전 문항에 자체 상세 해설과 네 선지의 설명을 제공합니다. 자체 검산과 전문 감수는 구분하며 전문 감수·현행 설계기준 개정 전체 대조는 미완료입니다. 검수 시트·미검수 후보는 서비스에 제공하지 않습니다. 다운로드 완료 파일은 해시 확인 후 재사용합니다. 직접 넣은 PDF/HWPX는 `data/inbox/`에 보관하고 `npm run pipeline -- watch`로 감시할 수 있습니다.

이미지 후보는 원본을 다시 그리지 않고 추출·경량화합니다. `data/assets.json`에서 승인된 필수 WebP만 개발 서버·빌드·오프라인 캐시에 포함합니다. 자세한 형식은 [가공 도구 안내](data/pipeline/README.md)에 있습니다.

## 검증과 배포

```sh
npm run check
npm test
npm run test:pipeline
npm run build
node scripts/verify-build.mjs
npm run audit
```

기존 3,490문항 원본 PDF의 최종정답 행을 직접 대조하려면 Python 요구 패키지와 Poppler의 `pdftotext`를 준비한 뒤 `npm run verify:official`을 실행합니다. `pdftotext`가 PATH에 없다면 `PDFTOTEXT` 환경 변수로 실행 파일을 지정할 수 있습니다.

`.openai/hosting.json`의 기존 Sites 프로젝트와 D1 `DB`를 유지합니다. 빌드는 `dist/client` 정적 앱과 `dist/server/index.js` Worker를 생성합니다. 원본 PDF·전체 문항 WebP·검수 대기·사용자 기록/백업은 빌드에서 제외하고 공식 원본 공고를 연결합니다. 소스의 원본 보관 파일은 임의로 삭제하지 않습니다. 외부 이미지 저장소나 새 R2를 도입하지 않습니다.

GitHub `origin`은 PublicService 저장소를 유지합니다. Sites 소스는 무시되는 `.deployment/site/`에 동기화하고 공식 source helper로 저장·패키징·배포합니다. 배포는 사용자가 명시적으로 요청한 경우 진행하며 기존 audience를 유지합니다. 운영 데이터베이스 기록은 소스에 포함하지 않습니다.

진행 상황과 남은 검수는 [PROGRESS.md](PROGRESS.md)에 기록합니다.

## 2017년 이후 전과목 확대

전체 확대는 진행 중입니다. 첫 검증 묶음으로 사회복지학개론 국가직 2025·2026년, 지방직 2024·2025년 80문항과 자체 핵심/선지 해설을 추가했습니다. 기존 공통과목을 공유하는 사회복지 직렬의 80·100문항 모의고사를 지원합니다. 법령명 변경으로 현행 정답을 확정하지 않은 문항은 현행 채점에서 제외하고 출제 당시 공식 정답은 보존합니다. 전문 감수·현행 법령 전체 검토는 미완료입니다.

연도별 실제 수록 수와 미확보 범위는 [전체 확대 현황](EXPANSION.md), 수집·추출·검수 후 등록 명령은 [로컬 실행 안내](LOCAL_SETUP.md)를 참고하세요. 원본/추출 후보 수는 서비스 등록 수가 아닙니다.

## 누락 기출 지속 구축

일반토목 응용역학개론·토목설계는 국가직/지방직2022~2026 각200문항(합계400)을 수록한다. 2023 국가직·2022 국가/지방직 공식 첨부의 직접 주소404는 정상 브라우저 다운로드로 해결했다. `npm run intake:browser`는 보관한 공식 ZIP의 출처·해시를 확인하고 기존 수집 목록과 합친다. 수집 원본·문항 후보·학습 등록은 별도이며 미검토 자료를 자동 발행하지 않는다.

2017년 이후 누락 회차는 [EXPANSION.md](EXPANSION.md)의 시행처별 수록 범위를 기준으로 보충한다. 공식 원본에서 추가 확인한 27과목의 이름과 정답표 근거는 `data/expansion/observed-subjects.json`에 보관하며, 과목 등록과 문항 학습 등록을 구분한다. 출제 당시 기준 확인이 필요한 자료는 등록 보류로 남긴다. 자동 지속 작업은 사용자 요청으로 삭제했으며, 앞으로는 요청한 작업 단위로 진행한다.


## 스마트 기출 Android 다운로드

기존 Cloudflare Sites의 `/download`에서 직접 설치용 Android APK를 공개합니다. 다운로드에는 로그인이 필요하지 않습니다. 파일은 소스나 정적 빌드에 넣지 않고 `.openai/hosting.json`의 `DOWNLOADS` R2 바인딩으로 저장·스트리밍합니다.

- 공개 페이지: `/download`
- 공개 상태: `GET /api/android-release`
- 버전 고정 APK: `/downloads/smart-gichul-0.2.0.apk` (GET·HEAD·단일 Range·ETag 지원)
- 관리자 등록 화면: `/download-admin`
- 등록 API: `POST /api/admin/android-release` (기존 Sites 관리자 신원·이메일, 동일 출처, APK MIME·정확한 파일 크기 필요)

릴리스 메타데이터는 `src/android-release.js`에 고정합니다. 키·암호·학습 기록은 포함하지 않습니다. `python3 scripts/android-release.py --format apk`로 직접 설치용 APK를 빌드하고 Android 서명을 검증한 뒤 크기·SHA-256·공개 인증서 지문을 확인합니다. 검증된 파일을 관리자 화면에서 선택하면 브라우저 SHA-256과 R2 체크섬으로 검증하며, 이미 등록된 버전은 덮어쓰지 않습니다. 새 버전은 파일명·객체 키·메타데이터를 함께 갱신합니다. 관리자 UI의 접근 제어와 별도로 서버가 모든 업로드를 검증합니다.

직접 배포 APK는 개발자 업로드 키로 서명됩니다. Play App Signing 키와 다르므로 Play 스토어 버전으로 옮길 때 기존 앱을 삭제해야 합니다. 사용자에게 먼저 JSON 학습 기록 백업을 안내합니다. 실제 Android 기기의 설치·실행 확인은 서명·다운로드 검증과 구분합니다.


공인중개사 1차는 설정의 시험 선택에서 이용합니다. 2026 제37회 부동산학개론40문항과 민법16문항(자체 해설 초안)을 수록했으며, 민법24개 판례·조문 검토가 남아80문항 실전은 준비중입니다. 검토 범위/명령은 [COVERAGE.md](COVERAGE.md)와 [LOCAL_SETUP.md](LOCAL_SETUP.md)를 참고하세요. 2017~2025·2차 원본 확보를 학습 수록 완료로 표시하지 않습니다.
