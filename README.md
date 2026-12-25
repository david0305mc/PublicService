# 공:부 — 나의 합격 루틴

공무원 시험의 기출 풀이·복습·모의고사·학습 기록을 관리하는 웹앱입니다. 기존 운영 소스와 PC 수집 도구를 통합했습니다. 공식 기출 3,730문항과 예제 36문항을 제공합니다. 국가직·지방직 2024~2026 일반토목 전문과목 240문항에 수식·도면과 자체 상세 해설을 연결했습니다.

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

과목·직렬·단원은 `data/curriculum.json`, 연도별 학습 규칙은 `data/exam-rules.json`에서 관리합니다. 기존 3,766문항의 ID를 유지하며 본문·해설은 과목·연도별 97개 파일로 필요한 때 불러옵니다. 수정 후 `npm run content:generate`로 생성물을 갱신하고 함께 커밋합니다. 버전·보정·기록 호환성은 [콘텐츠 관리 안내](data/content/README.md)를 참고하세요. 설정의 ‘자료 수록·검수 현황’에서 실제 데이터 집계를 확인할 수 있습니다.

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
