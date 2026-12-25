# PC 로컬 실행

Node.js 22.13 이상, Python 3.9 이상을 사용한다. 모든 명령은 프로젝트 최상위에서 실행한다. 경로는 프로젝트 기준이며 인증 정보를 소스에 넣지 않는다.

```sh
npm ci
npm run dev
```

기본 주소: http://localhost:5173 . 포트 변경은 Windows·macOS 공통 `npm run dev -- --port 5174`.
동일한 호스트와 포트를 유지해야 기존 브라우저 기록에 접근할 수 있다. `localhost`와 `127.0.0.1`은 저장 공간이 다르다.

## Python 준비

```sh
python -m venv .venv
```

Windows PowerShell:
```powershell
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe scripts/pipeline.py --help
```

macOS/Linux (`python` 대신 `python3` 사용 가능):
```sh
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python scripts/pipeline.py --help
```

## 자료 및 이미지

```sh
npm run pipeline -- init
npm run pipeline -- process-inbox
npm run pipeline -- watch
```

`init`은 필요한 로컬 폴더를 준비한다. `process-inbox`는 직접 넣은 PDF를 보존·중복 검사한 뒤 텍스트/좌표를 추출한다. `watch`는 같은 처리를 10초 간격으로 반복하고 Ctrl+C로 종료한다. 자동 문항 발행은 하지 않는다.

원본은 `data/originals/`, 직접 추가 파일은 `data/inbox/`, 검수 대기는 `data/staging/`에 보관한다. 개인정보·백업·원본 신규 파일은 Git에서 제외하며 웹서버가 제공하지 않는다. 기존 추적 중인 `public/exams` 원본은 보존한다. 일반 정적 빌드에는 PDF를 넣지 않는다.

검수 없이 문제은행을 자동 발행하지 않는다. 공식 공고·이용 조건을 확인하고 수집 manifest를 작성한다. 자세한 형식은 `data/pipeline/README.md`를 참고한다.

## 검증

```sh
npm run check
npm test
npm run test:pipeline
npm run verify:official
npm run audit
npm run build
```

## 백업 및 복원

학습 설정의 기록 백업으로 JSON을 저장한다. JSON에는 이름·학습 기록이 포함되므로 `backups/` 등 Git 제외 폴더에 보관한다. 복원 기능은 설정에서 실행하며 형식 검증과 확인 후 적용한다. 복원 직전 현재 기록도 먼저 백업한다.
원본과 가공 자료 이동 시 `data/originals/`, `data/staging/`, `data/inbox/`, `public/images/`, 출처 manifest를 함께 복사한다. `.env`, `.git` 인증 설정, `.venv`는 다른 PC로 복사하지 않는다.

## 오프라인

온라인에서 한 번 로드한 뒤 오프라인 준비 완료 안내를 확인한다. 앱과 승인된 필수 이미지만 캐시하며 원본 PDF·공식 외부 링크는 오프라인 대상이 아니다. 서비스 워커는 localhost 또는 HTTPS에서 동작한다. 브라우저 캐시 삭제·용량 회수 시 재접속이 필요하다.

실행 중인 개발 서버의 HTTP 확인: `node scripts/smoke.mjs` (다른 포트는 뒤에 `http://localhost:포트` 추가).

## 공식 자료 수집 및 일반토목 검수

```sh
npm run collect -- --from-year 2013 --to-year 2026
npm run pipeline -- download data/pipeline/national-2026-download.json
npm run pipeline -- unpack data/originals/downloads/national-2026-data-portal.zip
```

`collect`는 국가직 응용역학개론·토목설계의 공개 공식 목록만 조회한다. 공개 카탈로그에 있는 출처/책형/첨부 ID를 저장하며 정답이나 문항을 추정해 만들지 않는다. `download`는 확인된 공공데이터포털 공식 묶음을 해시 검증 후 저장하고 완료 파일은 재사용한다. ZIP/HWPX 신규 원본은 Git 제외 폴더에 보관한다.

다른 PC에서도 위 다운로드·압축 해제 뒤 다음 명령으로 동일한 상대경로의 원본 해시를 확인하고 일반토목 40문항 후보·검수 시트를 재생성한다. 개별 파일명과 해시는 `data/imports/national-2026.json`에서 읽는다.

```sh
npm run prepare:civil
npm run publish:civil
npm run verify:civil
npm run review:civil
```

현재 PC의 검수 중간 결과까지 재사용하려면 `data/originals/`, `data/staging/`을 함께 복사해도 된다. 사용자 학습 백업과 구별한다.

검수 시트는 `data/staging/civil-review.html`을 PC 브라우저에서 직접 연다. 필요한 도면이 내장되어 오프라인에서도 확인 가능하다. 노란 수식은 HWP 원본 스크립트이며 변환 검수 전이다. 자체 해설 4개는 검산 초안이고 공식 최종정답 번호 일치 확인 후 상세 해설 검수 대기 상태다. 이 파일은 개발 서버·서비스 빌드에서 제공하지 않는다.

`data/inbox/`는 PDF와 HWPX를 모두 지원한다. HWPX 추출 결과는 `questions.json`, PDF는 `pages.json`으로 원본 해시별 검수 대기 폴더에 생성된다. 공식 최종정답은 현재 운영 원본 보관본에서 확보해 대조했다. 다른 신규 자료는 `data/inbox/`에 넣어 검수한다.

## 운영 소스 통합 후 실행·배포

현재는 기존 운영 Worker·D1 `DB`를 보존한 구조다. `npm run build` 결과는 `dist/client`와 `dist/server/index.js`이며 원본 PDF/전체 문항 WebP는 기본 제외된다. 운영 D1 기록·관리자 기능은 유지하고 로컬 기본 서버는 계정 동기화 없이 기기 저장으로 학습한다. `node scripts/verify-build.mjs`로 전체 3,646개 ID, Worker/마이그레이션, 비공개 파일 제외를 검사한다.

운영 소스/원격 work에서 2026 국가직 공식 최종정답 PDF를 복구했다. 일반토목 40개 키는 `data/civil-answer-keys.json`에 별도 보관하고 `prepare:civil`에서 연결한다. 이제 최종정답 PDF를 사용자에게 따로 받을 필요가 없다. 2026 국가직 일반토목 40문항은 학습용으로 연결했다. 공식 최종정답·원문 토큰·원본 도면 픽셀을 대조했고, 상세 해설은 자체 검산 상태이다. 전문 감수·현행 설계기준 개정 전체 대조는 미완료다.

`verify:official`의 174개 과목 회차 PDF 행 직접 대조는 Poppler `pdftotext`가 필요하다. PATH에 등록하거나 `PDFTOTEXT` 환경 변수로 지정한다. 앱 실행에는 Poppler가 필요 없다. 프로젝트 소스에는 특정 PC의 실행 파일 경로를 하드코딩하지 않았다.


## 일반토목 다른 연도·지방직 재생성

```sh
npm run collect:portal -- --exam all --from-year 2025 --to-year 2026 --download
npm run pipeline -- unpack data/originals/downloads/national-2025-data-portal.zip
npm run pipeline -- unpack data/originals/downloads/local-2025-data-portal.zip
npm run prepare:civil
npm run prepare:civil:series
npm run publish:civil
npm run verify:civil
npm run verify:civil:series
```

collect:portal은 공식 포털의 현재/과거 묶음 공개 목록과 이용 조건을 확인한다. --download 생략 시 목록만 저장한다. CAPTCHA/접근 확인이 필요하면 중단한다. 해시 영수증이 있는 완료 파일은 재사용하고 다른 기존 원본은 덮어쓰지 않는다. 미완료 전송은 다음 실행에 해당 파일부터 다시 받으며 바이트 단위 이어받기는 아니다. 현재/과거 카탈로그에 없는 연도는 공식 공고 또는 data/inbox 직접 투입으로 보완한다.

2025년 네 전문 시험지 등록부 data/civil-papers.json의 원본 해시와 최종정답 PDF를 검증한다. 명시적 원본 크롭은 data/civil-crops.json, 자체 해설은 data/civil-2025-explanations.json이다. 2026 국가직 자체 해설은 data/civil-explanations.json에 유지한다. publish:civil은 사이트 배포가 아니라 검수된 120문항 모듈·승인 이미지 재생성 명령이다. 원본·중간 결과는 Git 제외이며 새 PC에서 재가공할 때 다운로드/압축해제가 필요하다. 기본 학습은 Git 소스와 npm ci만으로 된다.

기출 화면에서 국가직 2025~2026·지방직 2025 전문과목 각 20문항, 모의고사 메뉴에서 각 회차 5과목 100문항을 이용한다. 공통과목은 공유한다. 확보한 2026 지방직 PDF는 아직 등록하지 않았다.

원문 수식 277개는 검증한 문법만 네이티브 MathML로 변환한다. 미지원 명령은 중단하며 원문 스크립트를 보존한다. 무손실 WebP 76개 합계 488,000B, 본문/보기 위치와 원본 크롭 좌표 보존, 리사이즈·재그림 없음. 승인 파일만 빌드/오프라인 캐시 포함. verify-build와 실행 중인 서버의 smoke 명령으로 검사한다.

review:civil HTML은 초기 2026 추출 진단용이며 최신 해설·표시 확인은 앱과 두 해설 JSON을 사용한다. 자체 검산과 전문 감수/현행 기준 검토는 구별한다. 전문 감수와 현행 설계기준 개정 전체 대조는 미완료이다.
