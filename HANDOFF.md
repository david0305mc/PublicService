# 경찰·소방·한능검 인수인계

2026-12-30 시작. 별도 워크트리 /private/tmp/ps-exam-2022-26, 브랜치 exam-2022-26. 기존 작업 폴더에 미커밋 변경이 있으므로 덮어쓰지 않는다.

## 2026

- 경찰청 공개 답안 HWP 재대조 완료. 2차 100개 지원. 1차는 공고 140917 정정 가답안까지만 확인했다. 경찰학 9번 정정에 유의하고 최종 공고 확인 전 100개 보류.
- 소방 126개 지원. 소방관계법규는 공채 25개를 경채 40개에 대응. 응급처치학개론 5·16·20·30은 [검토표](mobile/content/reviews/fire-2026-emergency-holds.md) 참조.
- 한능검 심화 79·78·77회 및 기본 79·77회 250개 지원. 기존 심화 80·81회 유지.
- 기출 해설집에서 공식 문제지를 함께 사용하는 일회성 답안지다. 정규 문제은행과 학습 기록, 포인트에 합산하지 않는다.
- 원본 재검증은 scripts/mobile_police_audit.py 1 및 2, tests/test_mobile_guides.py, 앱 테스트는 mobile/test/paper_sheet_test.dart. 원본은 Git에 넣지 않는다.

연도별 확인 순서는 경찰 → 소방 → 한능검이다. 웹·APK 변경 금지.

## 2025 → 2022년 대조 결과

2025·2024·2023·2022년 각각 경찰 1·2차 → 소방 공고 → 한능검을 확인했다. 공식 원문 대신 외부 시험지 링크와 앱 내 정답 대조 기능을 사용한다. 과거 회차 중 한능검 32종 1,600문항에 원본 쪽수와 자체 해설을 연결했다. 경찰은 아래에 기록한 과목 외에는 채점 전용이다.

|연도|경찰 채점|소방|한능검 채점|
|---|---:|---|---|
|2025|200|구 공고 대조 필요|73~76회 6종 300|
|2024|200|구 공고 대조 필요|69~72회 6종 300|
|2023|200|구 공고 대조 필요|63~68회 10종 500|
|2022|199|당시 과목과 구 공고 확인 필요|57~62회 10종 500|

- [경찰청 공개 자료](https://public.jinhakapply.com/PoliceV2/Notice/List.aspx?CurrentPage=1&CategoryID=9)에서 시험지와 정답을 확인했다. 2023년 1차 정답 HWP의 공개 텍스트는 24번 도중에 끝난다. 21~40번은 같은 파일의 전체 표 이미지에서 전사 후 상단 숫자 모양과 대조했다. 2022년 2차 경찰학 31번은 정답 없음으로 표시되어 채점 제외.
- [한능검 정답 보기](https://www.historyexam.go.kr/web/qbank/answer)와 자료실 PDF를 번호·배점별로 대조했다. 74회는 [심사 공고](https://www.historyexam.go.kr/web/notice/list/4772) 본문의 회차 오기와 별개로 양쪽 모두 일치했다. 63회 심화 42번은 조회값 ⑤보다 [정정 PDF](https://www.historyexam.go.kr/web/qbank/res/5251)와 [전원 정답 공고](https://www.historyexam.go.kr/web/notice/list/4716)를 우선한다.
- [소방청 현행 게시판](https://gongmuwon.gosi.kr/spcsv/EvmArPrblmCransGdLst.do)은 2026년만 확인. [2025년 옛 공고](https://119gosi.kr/front/board/view.php?code=notice&no=2922)는 DNS 오류. [2025년 재게시본](https://sobang.conects.com/exam_info/bbs/view_m/?document_idx=2996511)은 단독 근거로 채점에 사용하지 않았다.
- 옛 원본은 기존 저장소 data/originals/exam-sheets/에만 보관한다. 별도 워크트리에서는 `.venv/bin/python scripts/mobile_past_sheets.py --source /Users/david/Dev/AISlob/PublicService/data/originals/exam-sheets`. 40종 원본과 앱 자산이 일치해야 한다. 원본 전체가 없는 환경에서는 Flutter의 paper_catalog_test.dart 및 paper_sheet_test.dart로 확인한다.
- 다음 작업은 소방청 구 공고의 공식 이관처 및 경찰 2026년 1차 최종 공고 재확인, 과거 연도 해설 작성 순이다. 2026년부터 역순을 유지한다.

## 한능검 해설 검증

57~76회 심화·기본 32종 전체 1,600개에 자체 해설, 원본 쪽수와 배점을 연결했다. 전문감수·현행 기준 검토 완료로 표시하지 않는다. 63회 심화는 2023-02-11 시행으로 정정 공고일과 구별한다. 입력 49개, 채점 50개, 42번은 제출 후 2점 및 사유를 표시한다. 이 범위의 해설을 다시 작성할 필요는 없다.

한능검 원본은 data/originals/exam-sheets/ps5-게시물번호-0.pdf, 정답표는 같은 이름 끝 -1.pdf. 자체 해설은 mobile/content/paper-notes/게시물번호.json에 있다. 임시 OCR 텍스트에는 오인식이 있어 원본 PDF를 우선한다.

## 경찰 해설 재개 위치

- 2022~2025년 경찰 799개 중 100개에 자체 해설과 참고 링크를 연결했다. 나머지 699개는 채점 전용이다.
- 2026년 1차는 [백석문화대 정답 재게시본](https://www.bscu.ac.kr/bbs/police/795/39617/download.do)도 대조했으나 경찰청 최종 공고 보류를 유지한다. 소방 4문제의 국내 기준과 과거 원본 보류도 유지한다.
- 2025년 2차 순경 공채(140811) 헌법 20개·형사법 40개·경찰학 40개 완료. 경찰청의 HWP 공개 미리보기와 [문제지 PDF 재게시본](https://www.notebase.kr/past-exams/15304)의 시험명·목차·도입부를 대조했다. 전체 본문 동일성은 미확인이다. 문제지 인쇄 쪽수를 쓰고 공식 최종 답안(140815)으로 채점한다. 재게시 PDF의 해시와 출처는 과목별 police-140811-*.json에 기록했다. 원문·외부 해설은 포함하지 않는다. 법령·판례는 문항별로 링크를 두고 감수 완료로 표시하지 않는다.

## 다음 세션 시작 순서

1. 작업 폴더에서 AGENTS.md 및 진행 문서를 확인한 후 git fetch origin, git status -sb, git diff --stat origin/main HEAD로 비교한다. GitHub 연결 도구로 반영해 로컬과 원격의 커밋 ID가 다를 수 있다. .venv, data/originals, data/staging 연결과 원본은 커밋하지 않는다.
2. 위 보류 건의 새 공식 자료가 있는지 확인한다. 새 근거가 없으면 **2025년 1차 경찰 헌법 1번**부터 시작한다. 경찰청 게시물 번호는 아래 표의 시험지 / 정답 순이다. 연도별로 경찰 해설 후 소방 공식 자료 유무와 한능검 기존 결과를 확인한다.

|연도|경찰 2차|경찰 1차|
|---|---|---|
|2025|140811 / 140815 완료|140531 / 140603|
|2024|140237 / 140265|140028 / 140030|
|2023|139902 / 139904|139716 / 139783|
|2022|134406 / 135359|131517 / 131527|

3. 모바일 자료 mobile/content/past-sheets.json의 paperUrl과 과목, 번호를 기준으로 연결한다. 경찰청 원본과 대조할 수 있는 공개 열람본을 확보한다. 인쇄 쪽수·정답·보기와 시험 당시 법령을 확인한 문항만 mobile/content/paper-notes/police-140531-constitution.json에 작성한다. 140811 자료를 형식 예시로 사용한다. 이후 형사법(criminal)과 경찰학(science) 순이다. 임시 도구 /tmp/ps5-pol-extract.py의 과목별 쪽수 범위는 140811 전용이므로 다음 시험지에 맞게 재확인한다.
4. 과목별로 루트에서 `.venv/bin/python -m unittest discover -s tests -p test_mobile_past_sheets.py`, mobile에서 `flutter test --no-pub test/paper_catalog_test.dart test/paper_sheet_test.dart` 실행 후 문서에 수량과 다음 위치를 기록하고 최신 main과 비교해 반영한다.

### 2025년 1차 열람 준비

[전과목 PDF 열람 경로](https://www.notebase.kr/past-exams/15303)에서 받은 /tmp/ps5-read-140531.pdf의 SHA-256은 a71867ca13bb1315779cab511a73a86630d8f71336ec6d2954539074eba43edc. 경찰청 HWP 공개 미리보기와 시험명·목차·응시 유의사항 도입부를 대조했다. 본문 전체 동일성은 미확인이다. 헌법 1~4쪽, 형사법 5~11쪽, 경찰학 12~16쪽으로 2차와 쪽수 범위가 같다. 임시 파일이 남아 있다면 `.venv/bin/python /tmp/ps5-pol-extract.py 140531 헌법 1`로 첫 문항을 확인한다. 20·40·40개 번호까지 확인했고 1차 해설은 아직 작성하지 않았다.

## 이번 세션 검증

2025년 2차 경찰학 반영 후 40종 원본, 앱 정규 문항 11,088개와 이미지 3,626개, 앱 이미지 변환 3,121개, 웹 고정 파일 4,291개 일치. Node 53개, Python 29개, Flutter 전체 458개 통과(2개 건너뜀), 정적 분석 이상 없음. 세 과목 100개에 모두 풀이와 근거가 연결되는지 검사하도록 강화한 답안지 테스트 21개 통과. 웹·APK는 변경하지 않았다.
