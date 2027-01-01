# 기술자격 필기 자체 연습

2026년 필기 과목을 기준으로 앱에서만 제공하는 자체 제작 4지선다 세트다. 각 과목은 20문항으로 구성한다. 2026은 출제기준 적용 연도이고 실제 시험 회차를 뜻하지 않는다.

|종목과 큐넷 안내|과목 순서|문항|시간|연습 판정|
|---|---|---:|---:|---|
|[산업안전기사](https://www.q-net.or.kr/crf005.do?id=crf00503&jmCd=1431)|산업재해 예방 및 안전보건교육, 인간공학 및 위험성 평가·관리, 기계·기구 및 설비 안전 관리, 전기설비 안전 관리, 화학설비 안전 관리, 건설공사 안전 관리|120|180분|각 과목 40점 이상, 평균 60점 이상|
|[전기기사](https://www.q-net.or.kr/crf005.do?id=crf00503&jmCd=1150)|전기자기학, 전력공학, 전기기기, 회로이론 및 제어공학, 전기설비기술기준|100|150분|각 과목 40점 이상, 평균 60점 이상|
|[전기기능사](https://www.q-net.or.kr/crf005.do?id=crf00503&jmCd=7780)|전기이론, 전기기기, 전기설비|60|60분|전체 60점 이상|

[시험시간](https://www.q-net.or.kr/rcv001.do?gId=&gSite=0&id=rcv00104)과 각 종목의 시험정보를 참고했다. 전기기능사 과목별 20문항은 연습을 위한 자체 배분이다. 실기는 포함하지 않는다.

## 자료 범위와 검토

- [큐넷 가답안·확정답안 안내](https://www.q-net.or.kr/anc002.do?gId=04&gSite=Q&id=anc00203)에서 CBT 필기는 공개 대상에서 제외된다. 세 종목 모두 재사용 가능한 2026년 공식 필기 문제와 확정답안 쌍을 확인하지 못해 기출 수록을 보류했다. 복원 문제나 공식 시험지·정답을 전재하지 않았다.
- 산업안전 개념 참고 자료는 [위험 통제 순서](https://www.cdc.gov/niosh/hierarchy-of-controls/about/index.html), [인간공학적 위험 요인](https://www.cdc.gov/niosh/ergonomics/ergo-programs/risk-factors.html), [위험 에너지](https://www.osha.gov/control-hazardous-energy/), [기계 물림점](https://www.osha.gov/etools/woodworking/machine-hazards/nip-points), [굴착](https://www.osha.gov/etools/construction/trenching), [비계](https://www.osha.gov/etools/scaffolding/faqs)다. 해외 자료는 개념 참고에 한정한다.
- 전기 개념은 [도체 선정](https://www.electrical-installation.org/enwiki/Conductor_sizing%3A_methodology_and_definition), [무효전력](https://www.electrical-installation.org/enwiki/Reactive_power_of_capacitors), [교류](https://www.allaboutcircuits.com/textbook/alternating-current/chpt-1/what-is-alternating-current-ac)를 참고했다.
- 해설은 자체 작성 초안이다. [산업안전보건기준에 관한 규칙](https://www.law.go.kr/법령/산업안전보건기준에관한규칙), [전기설비기술기준](https://www.law.go.kr/행정규칙/전기설비기술기준)과 현행 KEC 전수 대조, 전문 감수 및 2027년 기준 검토가 남아 있다. 현장 작업 지침으로 사용하지 않는다.

## 유지보수

과목 파일의 번호는 1부터, answer는 0부터 시작한다. scripts/mobile-technical.mjs가 practice-2026-과목ID-번호 형식의 고정 ID를 부여한다. 기존 번호를 다른 문항에 재사용하지 않는다. 공식 기출 확보 시 출처·사용 조건·시험일·책형·원본 및 최종정답 해시를 별도로 검증하고 독립 ID로 추가한다.

node --test tests/mobile-technical.test.mjs로 구성과 계산형 104개를 검사한다. 앱 자료 생성 후 mobile/test/technical_practice_test.dart에서 시험별 범위, 시간, 이어 풀기, 백업과 채점 경계를 확인한다. 산업안전기사에서 실제 풀이 시간이 150분을 넘으면 동기화 허용 시간을 초과해 결과 요약은 로컬에만 남는다.
