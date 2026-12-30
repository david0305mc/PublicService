# 경찰·소방·한능검 인수인계

2026-12-30 시작. 별도 워크트리 /private/tmp/ps-exam-2022-26, 브랜치 exam-2022-26. 기존 작업 폴더에 미커밋 변경이 있으므로 덮어쓰지 않는다.

## 2026

- 경찰청 공개 답안 HWP 재대조 완료. 2차 100개 지원. 1차는 공고 140917 정정 가답안까지만 확인했다. 경찰학 9번 정정에 유의하고 최종 공고 확인 전 100개 보류.
- 소방 126개 지원. 소방관계법규는 공채 25개를 경채 40개에 대응. 응급처치학개론 5·16·20·30은 [검토표](mobile/content/reviews/fire-2026-emergency-holds.md) 참조.
- 한능검 심화 79·78·77회 및 기본 79·77회 250개 지원. 기존 심화 80·81회 유지.
- 기출 해설집에서 공식 문제지를 함께 사용하는 일회성 답안지다. 정규 문제은행과 학습 기록, 포인트에 합산하지 않는다.
- 원본 재검증은 scripts/mobile_police_audit.py 1 및 2, tests/test_mobile_guides.py, 앱 테스트는 mobile/test/paper_sheet_test.dart. 원본은 Git에 넣지 않는다.

다음은 2025년 경찰 → 소방 → 한능검, 이후 2024·2023·2022년 같은 순서. 웹·APK 변경 금지.

## 2025 → 2022년 대조 결과

2025·2024·2023·2022년 각각 경찰 1·2차 → 소방 공고 → 한능검을 확인했다. 공식 원문 대신 외부 시험지 링크와 앱 내 정답 대조 기능을 사용한다. 과거 회차 중 한능검 7종 350문항에 원본 쪽수와 자체 해설을 연결했다. 그 외에는 채점 전용이다.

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

## 2025년 한능검 작업 결과

- 자료실 게시물 5273의 12쪽을 원본과 대조했다. 채점 후 문항을 펼치면 자체 해설이 표시된다. 선지별 상세 해설·전문 감수는 미완료다.
- 63회 심화 시험일은 정정 게시일과 구별해 2023-02-11로 수정했다. 전원 정답 처리 및 제출 전 해설 숨김 테스트를 포함해 답안지 Flutter 테스트 18개, Python 전용 테스트 2개 통과. 분석 경고 없음.
- 75회 심화(5271)·기본(5272)도 문항별 풀이를 작성했다. 74회 심화(5270) 풀이도 작성했다. 73회 심화(5269)·기본(5268)는 이미지 원본 24쪽을 보고 작성했다. 2024년 72회 심화(5266) 완료. 다음 회차는 71회 심화(5264)·기본(5263). 한능검 원본 경로는 data/originals/exam-sheets/ps5-게시물번호-0.pdf, 정답표는 같은 이름 끝 -1.pdf. 해설은 mobile/content/paper-notes/게시물번호.json에 저장한다.

73회까지 반영한 시점에 앱 원본 대조, 모바일 자료 검사, 웹 고정 검사 4,291개, Node 53개, Flutter 457개 통과(2개 건너뜀), 정적 분석 이상 없음. 2025년 6종의 모든 문항에 풀이와 배점이 연결되는지 회귀 테스트로 확인했다.
