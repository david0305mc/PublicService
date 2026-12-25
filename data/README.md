# 공식 기출 자료 출처와 검증

## 텍스트로 수록한 기본 40문항

2025년 4월 5일 시행 국가공무원 9급 공개경쟁채용 필기시험 **나책형**, 행정법총론 1~20번과 행정학개론 1~20번, 총 40문항입니다.

- 제공·출제: **인사혁신처**
- [공식 문제 공개 공고](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=4689)
- [공식 최종정답 공고 — 2025년 4월 14일](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=4704)
- [공공데이터포털: 인사혁신처 국가직 9급 공채 기출문제](https://www.data.go.kr/data/15060915/fileData.do) — 이용허락범위 제한 없음, 2026년 12월 24일 확인.

문제 공개 공고의 첨부 ZIP에서 두 과목의 원본 PDF만 추출했습니다. 최종정답 공고의 PDF를 함께 보관합니다. 제3자 교재나 학원 해설은 사용하지 않았습니다.

## 파일과 전사 원칙

- `public/exams/national-2025-law.pdf`: 공식 행정법총론 원본, 4쪽.
- `public/exams/national-2025-admin.pdf`: 공식 행정학개론 원본, 2쪽.
- `public/exams/national-2025-answers.pdf`: 공식 최종정답표, 4쪽. 두 과목은 4쪽의 연번 40·41행입니다.
- `official-answer-keys.json`: 최종정답표에서 독립 추출한 1부터 시작하는 정답 번호입니다. 앱에서는 0부터 시작하는 보기 인덱스로 변환합니다.
- `official-sources.json`: 제공기관·자료 목록·파일 크기와 SHA-256 해시입니다.

문제 번호와 보기 순서를 유지했습니다. PDF 문항의 공백·줄바꿈을 웹 읽기에 맞게 정리하고, 박스 지문은 별도 문단으로 표시했습니다. 법령 인용의 장식 괄호 등 PDF 텍스트 추출에 포함되지 않는 서식은 원본 PDF에서 확인할 수 있습니다. 문항별 `page`는 문제 원본의 해당 쪽을 가리킵니다.

해설과 단원 태그는 **공:부 자체 작성**입니다. 공식 해설이나 현재 법령에 대한 법률 자문이 아닙니다. 특히 정부조직·재정·법령 관련 지문은 **2025년 출제 당시 기준**으로 채점하며 이후 개정에 맞춰 문제 원문을 변경하지 않습니다.

## 검증 방법

1. 문제 원본의 쪽별 왼쪽·오른쪽 단을 순서대로 읽어 20문항과 각 보기 4개를 추출합니다.
2. 문제·보기 텍스트의 전사 결과를 원본과 대조합니다. 공백·줄바꿈 차이만 무시합니다.
3. 최종정답 PDF의 과목명과 책형을 확인한 뒤 20개 답을 모두 대조합니다. 원본 4쪽 표도 시각적으로 확인했습니다.
4. `npm test`에서 40문항의 정답과 메타데이터, 원본 파일 해시, 복습·약점 분석 연결을 확인합니다.

PDF 직접 대조는 `pymupdf`가 설치된 Python으로 `python scripts/verify-official.py`를 실행합니다. 앱 자체에는 Python 의존성이 없습니다.

## 전체 시험지

9급 국가직·지방직 2013~2026년 정기 시험 28회와 2017년 추가선발 2회에 국어·영어·한국사·행정법총론·행정학개론이 과목별 20문항씩 있습니다. 교육학개론은 국가직 2013~2026년 및 지방직 2019~2026년 정기 시험 22회분입니다. 지방직 2019~2022년 교육학개론은 교육청용 최종정답표를 별도로 연결합니다. 2025년 국가직 7급 제2차는 행정법과 행정학 각 25문항입니다. [7급 문제](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5998)와 [최종정답](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5999)을 함께 확인합니다.

2017년 지방직 9급 한국사 13번, 2021년 지방직 9급 국어 3번, 2025년 국가직 7급 행정법 21번은 공식 정답이 없어 정답을 null로 보존합니다. 현행 기준으로 채점을 제외하는 문항은 별도 검토 이력으로 관리합니다.

복수 정답은 정답표의 번호를 배열로 저장합니다. 2014년 국가직 9급 영어 S책형 5번은 ①·③, 2018년 지방직 9급 행정학개론 B책형 18번은 ①·③, 2023년 국가직 9급 한국사 나책형 8번은 ①·②입니다. 앱에서 채점할 때는 0부터 시작하는 `acceptedAnswers`에 선택한 번호가 있는지 확인합니다.

## 텍스트로 전환한 3,450문항

각 문항의 `text`에 공통 지문, 문제와 보기를 함께 저장합니다. `src/transcript.js`가 같은 본문을 학습·모의고사·결과·관리자 화면에 표시합니다. 2022년 국가직 5과목 100문항은 PDF 안의 그림 문자에서 보기 번호와 기호를 복원했습니다. `src/text-marks.js`는 PDF의 밑줄과 본문이 대응하는 구간을 UTF-16 위치로 기록하므로 원문 수정 시 함께 확인합니다. 추출된 글자가 원본의 도표·배치·기호·밑줄을 모두 재현하지는 못합니다. 문항의 원본 PDF 링크에서 해당 쪽을 확인하세요.

문항별 WebP 파일은 저장소에서 검증용으로 보존합니다. 개발 서버와 배포본은 시험 자료 중 문제지·정답표 PDF만 제공하며, 서비스 워커는 업데이트할 때 예전 스캔 캐시를 비웁니다. 과거 이미지 위에 쓴 필기는 기기에 남아 있지만 텍스트 줄바꿈에 따라 위치가 달라질 수 있습니다.

- 국가직 2025 국어·영어는 위 4689·4704 공고의 나책형입니다.
- 국가직 2024년 3월 23일 [문제](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=4461) 및 [4월 1일 최종정답](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=4464)
- 지방직 2025년 6월 21일 [문제](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=4738) 및 [6월 30일 최종정답](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=4742). 행정학개론은 지방행정을 포함합니다.

`src/earlier-papers.js`에 108개 시험지의 문제 및 최종정답 공고 번호, 책형, 쪽수, 단원, 검색 본문, 핵심 해설을 담고 `src/earlier.js`에서 공고와 원본을 연결합니다. `2017extra`는 추가선발 회차입니다. `src/history-earlier.js`에는 2021~2024년 한국사 160문항의 선지별 근거도 있습니다.

`src/papers.js`, `src/archive.js`, `src/scan-questions.js`와 과목별 은행 파일(`extra-bank.js`, `history-bank.js`, `education-bank.js`, `seven-bank.js`)은 검색용 텍스트와 풀이 자료 및 원본 링크를 관리합니다. 각 공식 문항에 sourceUrl과 answerSourceUrl을 기록합니다.

`paper-keys.json`은 31회차 174개 시험지의 정답 행을, `exam-hashes.json`은 PDF 209개와 이미지 3,450개의 해시를 보관합니다. `npm test`는 수록 문항과 정답 행, 파일 무결성을 대조합니다. `python scripts/verify-official.py`는 PyMuPDF와 Poppler의 pdftotext로 40문항의 텍스트와 3,490개 공식 정답을 PDF에 직접 대조합니다. 이 검증에 자체 해설의 내용 감수는 포함되지 않습니다.

## PC 가공 자료와 기본 빌드

2026 국가직 9급 HWPX 51과목 수집은 `imports/national-2026.json`, 일반토목 키는 `civil-answer-keys.json`에 별도 기록했습니다. 40문항과 원본 도면 20개는 추출·정답 대조를 했지만 수식 표시/상세 해설 검수 전이므로 기존 학습용 기출 3,490문항에 합치지 않습니다.

기존 원본 PDF·전체 문항 WebP는 소스에 보존하고 일반 빌드에서 제외합니다. 운영 UI의 원본 링크는 공식 공고로 연결하며 로컬 서버에서는 보관 PDF를 열 수 있습니다. 승인 이미지 목록은 `assets.json`, 가공 절차는 `pipeline/README.md`를 확인하세요. 원본 신규 다운로드·검수 시트·사용자 백업은 Git에서 제외합니다.
