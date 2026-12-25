# 로컬 수집·가공 도구

`python scripts/pipeline.py --help` (가상환경 Python 사용).
`npm run pipeline -- init`으로 폴더 준비 후 `npm run pipeline -- process-inbox`로 직접 투입한 PDF/HWPX를 보관·텍스트 추출할 수 있다. `npm run pipeline -- watch`는 폴더를 10초 간격으로 감시한다(Ctrl+C 종료).

PDF 원본은 수정·삭제하지 않는다. 검수 대기 자료는 웹·빌드에 제공하지 않는다.

## 실행 순서

1. 기존 `public/exams/` 또는 `data/originals/`를 먼저 확인한다.
2. 직접 넣은 PDF: `python scripts/pipeline.py ingest data/inbox`. 내용 해시로 중복 저장을 방지하며 원래 파일명과 대응 기록을 만든다. `ingest public/exams`로 기존 파일도 별도 보관 가능하다.
3. ZIP: `python scripts/pipeline.py unzip data/originals/downloads/paper.zip`. PDF만 추출하고 해시별 저장한다. 경로 이탈·압축 해제 용량을 제한한다.
4. 텍스트·좌표·이미지/벡터 개수: `python scripts/pipeline.py extract public/exams/national-2025-admin.pdf`. 같은 원본 재처리는 생략한다. 스캔 PDF의 OCR, 자동 문항 경계·선지·공통 지문 판정은 미구현이다.
5. 원본을 육안으로 확인해 필요한 시각 자료만 crop manifest로 지정하고 `python scripts/pipeline.py crop data/pipeline/my-crops.json` 실행. 전체 문항을 이미지로 넣지 않는다. 도면 무손실, 사진 품질 75~85, 정확히 흰 여백만 제거한다. 원본 수치나 선을 생성하지 않는다. 크기 목표보다 가독성을 우선하여 100KB 초과는 보고만 한다.
6. `data/staging/placements/*.json`의 위치와 원본을 확인한 후 해당 문항의 `media` 배열에 병합한다. `data/assets.json`의 승인 목록만 개발 서버·빌드·오프라인 캐시에 포함된다. 새 이미지 등록 후 개발 서버를 재시작한다.
7. `npm run audit`, `npm test`, PDF 직접 대조 후 반영한다. 원문·최종정답·이용 조건·자체 해설·법령 검토 상태를 별개로 기록한다.

## crop manifest 형식

다음은 **형식 예시**이다. 실제 PDF 좌표·검수일·SHA-256·문항 ID를 입력해야 한다. 기존 전체 문항 WebP를 크롭하는 기능은 아직 없으며 현재 저장소에 해당 파일도 없다.

```json
{
  "images": [{
    "sourceFile": "data/originals/downloads/paper.pdf",
    "sourceSha256": "원본 파일의 SHA-256",
    "page": 1,
    "crop": [30, 100, 240, 260],
    "group": "national/2025/civil-mechanics",
    "kind": "diagram",
    "dpi": 160,
    "questionId": "실제 문항 ID",
    "target": "prompt",
    "afterParagraph": 0,
    "alt": "원본 도면의 내용과 표시된 단위",
    "reviewedBy": "검수자",
    "reviewedAt": "YYYY-MM-DD"
  }]
}
```

`target`은 `prompt` 또는 `option`, 보기이면 `optionIndex`(0~3) 필수. `afterParagraph`는 빈 줄로 나눈 문단의 0부터 시작하는 위치. 현재 렌더러는 WebP를 지원한다. SVG/KaTeX와 HTML 표 전용 블록은 다음 단계이다.

## 공식 첨부 다운로드

자동 공고 검색·로그인·CAPTCHA 대응은 구현하지 않았다. 사이트별 변경과 이용 조건을 검토하지 않고 대량 등록하지 않는다. 공식 공고에서 확인한 첨부 URL만 manifest에 넣는다. 다른 공식 주관기관은 allowlist 검토 후 추가한다.

```json
{
  "files": [{
    "url": "https://gongmuwon.gosi.kr/실제첨부경로",
    "noticeUrl": "https://gongmuwon.gosi.kr/실제공고경로",
    "termsUrl": "https://www.data.go.kr/실제이용조건경로",
    "termsCheckedAt": "YYYY-MM-DD",
    "termsNote": "직접 확인한 이용 조건",
    "filename": "national-2025-civil.pdf",
    "sha256": "확인한 원본 SHA-256"
  }]
}
```

`python scripts/pipeline.py download data/pipeline/sources.json`. 인증 정보·토큰을 URL에 넣지 않는다. 공식 HTTPS 호스트와 리디렉션을 검사하고 예상 해시와 PDF/ZIP 형식을 대조한다. 이미 받은 파일은 건너뛰며 기존 파일이 다르면 덮어쓰지 않고 중단한다. 네트워크 중단 시 `.part`는 재다운로드하고 완료 파일부터 이어간다(바이트 범위 이어받기는 미지원). 예상 해시가 없는 신규 자료는 공식 사이트에서 직접 저장 후 `ingest`한다.

자동 정답 연결·과목 분류·해설 작성·법령 검토·문제은행 발행은 미구현이며 사람 검수가 필요하다. 현재 도구를 자동 수집 전 과정 완료로 간주하지 않는다.

## 추가된 공식 카탈로그 및 HWPX 처리

- `npm run collect -- --from-year 2013 --to-year 2026`: 국가직 9급 두 전문 과목의 공개 과목별 목록을 조회. 카탈로그만 조회하며 자동 로그인·CAPTCHA·접근 제한 우회를 하지 않는다.
- `npm run pipeline -- download data/pipeline/national-2026-download.json`: 공공데이터포털에 인사혁신처가 배포한 2026 국가직 9급 51과목 HWPX ZIP을 확인된 해시로 다운로드. 현재 PC에서는 받은 파일 재사용 확인 완료.
- `npm run pipeline -- unpack data/originals/downloads/national-2026-data-portal.zip`: 원본 ZIP은 유지하고 PDF/HWPX만 안전한 해시 파일명으로 추출. `index.json`에 원래 ZIP 이름과 CP949 한글 표시 이름을 함께 보존한다. 기존 `unzip`은 PDF만 처리한다.
- `extract 파일.hwpx`: XML의 본문/선지/수식 스크립트/문자 스타일/이미지 참조를 보존하고 문항 후보로 분리. XML DTD/ENTITY와 ZIP 경로 이탈·과도한 압축 해제 크기를 거부한다. 참조 도면만 무손실 WebP로 변환하고 표제의 책형 마크는 문제 이미지 후보에서 제외한다.
- HWPX의 수식은 HWP 스크립트를 그대로 보존한다. 임의의 텍스트 수식 변환을 검수 완료로 표시하지 않는다. 네이티브 도형/표가 있으면 원본 XML과 `native-object-rendering-required` 상태를 남긴다.
- 문항 내 위치는 원문 문단과 토큰 순서, `target`, `optionIndex`, `paragraphIndex`, `tokenIndex`로 보존한다. 서비스용 `media.afterParagraph`와 혼동하지 않는다. 미검수 후보는 `public/images`에 복사하거나 `data/assets.json`에 승인 등록하지 않는다.
- `verify:civil`은 신규 40문항의 원문/수식 보존과 WebP 픽셀 일치 및 자체 계산 초안 4개만 검증한다. 공식 최종정답 대조 완료를 뜻하지 않는다.

자동 공고 검색 전 과정과 PDF 문항 자동 분리는 여전히 미구현이다. 이번 추가는 확인된 공식 과목 카탈로그 조회와 HWPX 구조 기반 후보 추출이다. 2026 최종정답 공고 5993은 확인했지만 전용 뷰어 첨부 파일을 아직 확보하지 못했다. 인증/암호화 우회나 제3자 정답 복사는 하지 않는다.

### 운영 소스 복구 후 정답 상태 정정

운영 `work` 원본 보관본에서 `public/exams/national-2026-answers.pdf`를 찾아 일반토목 40개의 최종정답 행을 대조했다. 키와 원본 해시는 `data/civil-answer-keys.json`에 기록했다. 위의 최종정답 미확보 기록은 당시 PC 단계의 이력이다. `prepare:civil`은 이 키를 연결하며 `verify:civil`이 실제 PDF 행과 다시 비교한다. 해설 초안 4개도 번호는 일치하지만 상세 해설/수식 검수 대기로 유지한다.
