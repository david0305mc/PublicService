# 공무원 미수록 과목 대조표

신규 과목 작업 대상은 2026년 시행 시험에 한정한다. 기존 수록 자료는 보존한다.

앱 `mobile-4216c11704b04cd435da` 기준. 공식 문항이 없는 63과목은 기존 77과목에서 갱신한 결과다. 이 중 35과목은 국가직·지방직 9급 정기시험 문제지와 정답표가 대응한다. 나머지 28과목은 2026년 자료를 별도로 확인해야 한다.

## 2026년 전산개발 80문항 수록 완료

두 전문과목 모두 2026년 국가직과 지방직 자료가 있다. 수록을 시작한 과목은 전체 미수록 목록에서 제외한다. 원본 해시로 `data/expansion/sources.json`에서 파일을 찾는다.

|시행처|과목|책형|원본|최종정답 쪽|문제지 SHA-256|
|---|---|---|---|---|---|
|국가직|컴퓨터일반|가|[컴퓨터일반_가.hwpx](https://www.data.go.kr/data/15060915/fileData.do)|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`6899d4f4f2cdf77e9b08f662df75254eb08949e6a9ec8364a9fa67254fd2abaf`|
|국가직|정보보호론|가|[정보보호론_가.hwpx](https://www.data.go.kr/data/15060915/fileData.do)|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`2538eb03c62d60b78082570dedf85ede48937e63ba4c58f30020fba7ca099e89`|
|지방직|컴퓨터일반|D|[컴퓨터일반-D.pdf](https://www.data.go.kr/data/15060917/fileData.do)|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`8393e10d0f46195b0c49a42b999ccc0adbe9b91fe62434da9270214ba569ce80`|
|지방직|정보보호론|D|[정보보호론-D.pdf](https://www.data.go.kr/data/15060917/fileData.do)|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`fa42f9b43fe87c6977efd7534378c0dabec1b5dae2966620d61c4ccf67834ded`|

국가직 HWPX는 표제와 추출본의 1~20번 및 각 4개 선지, 지방직 PDF는 표제와 1~20번을 확인했다. 정답표 4개 행을 눈으로 대조했다. 2026년 네 시험지 모두 자체 해설과 공식 채점을 반영했다.

## 9급 미수록 과목 착수 순서

전산개발 → 건축 → 전기 → 일반기계 순으로 전문과목을 묶고, 농업·산림자원·사서는 기존 수록 과목의 짝을 먼저 채운다. 이후에는 자료가 많은 과목부터 동률이면 가나다순으로 진행한다. 각 묶음은 2026년 국가직부터 진행한다.

아래 40건은 과목·시행처·연도 조합 수다. 같은 회차의 파일 형식과 책형은 중복 집계하지 않았다. 추가선발·교육청 시험은 제외했다. —는 이번 범위에서 대응 자료를 찾지 못했다는 뜻이다.

|순서|과목|앱 ID|국가직|지방직|조합 수|
|---:|---|---|---|---|---:|
|1|임업경영|`management`|2026|2026|2|
|2|전자공학개론|`electronics`|2026|2026|2|
|3|화학|`chemistry`|2026|2026|2|
|4|환경공학개론|`engineering`|2026|2026|2|
|5|회계학|`accounting`|2026|2026|2|
|6|간호관리|`nursing`|—|2026|1|
|7|경제학개론|`economicsintro`|2026|—|1|
|8|공중보건|`publichealth`|—|2026|1|
|9|공직선거법|`election`|2026|—|1|
|10|관세법개론|`customs`|2026|—|1|
|11|교정학개론|`corrections`|2026|—|1|
|12|국제법개론|`international`|2026|—|1|
|13|네트워크 보안|`network`|2026|—|1|
|14|노동법개론|`laborintro`|2026|—|1|
|15|데이터베이스론|`database`|2026|—|1|
|16|무선공학개론|`wireless`|2026|—|1|
|17|보건행정|`health`|—|2026|1|
|18|세법개론|`tax`|2026|—|1|
|19|알고리즘|`algorithms`|2026|—|1|
|20|정보시스템 보안|`systemsecurity`|2026|—|1|
|21|조경계획 및 설계|`landscapeplan`|2026|—|1|
|22|조경학|`landscape`|2026|—|1|
|23|지방세법|`localtax`|—|2026|1|
|24|지역사회간호|`communitynursing`|—|2026|1|
|25|지적전산학개론|`cadastralcomputing`|—|2026|1|
|26|지적측량|`cadastralsurvey`|—|2026|1|
|27|직업상담ㆍ심리학개론|`counseling`|2026|—|1|
|28|통계학개론|`statisticsintro`|2026|—|1|
|29|통신이론|`communications`|—|2026|1|
|30|형법|`criminal`|2026|—|1|
|31|형법총론|`criminalgeneral`|2026|—|1|
|32|형사소송법|`procedure`|2026|—|1|
|33|형사소송법개론|`procedureintro`|2026|—|1|
|34|형사정책개론|`criminology`|2026|—|1|
|35|회계원리|`accountingprinciples`|2026|—|1|

## 시험지별 검토 대기 목록

문제지 표제·번호와 최종정답 20칸을 기계 대조했다. 정답 후보는 지면 대조용이며 앱 채점에는 사용하지 않는다. 문제지 해시로 원본 목록을 검색한다. 회계학의 범위 표기는 추가 확인한다.

|과목|시행처·책형|정답표|1~20번 대조 후보|문제지 SHA-256|
|---|---|---|---|---|
|임업경영|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32233221333311144124`|`b1868098aef0104b55de08842d2ef4f134d040da0764794470535a504f0e82ff`|
|임업경영|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`14143231234441233234`|`d9f9b8b64c6c0ec263afeb5cc09ed61e46439229ee844a8303f5e6b9cf9bb6bb`|
|전자공학개론|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`22214114224311333323`|`d4fdfa15c697c2d45e1a9bb7257bac3214736b49648c78fdf8613f51b515f547`|
|전자공학개론|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`42211431443432343141`|`ef97957a3433971220903454a0fcf991d3951734f632a3b96f279958ad175508`|
|화학|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`21422332121244243143`|`005db1f1f3bf0f56206495e3bb6352ee90f9dfff106611ad60412ab3d31eacd9`|
|화학|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`21432213244122111343`|`89205171aed43d2c4d0bbb36f5a6c9d3d83ac056946ac5daa2d1d234a14b4488`|
|환경공학개론|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32123411133224314443`|`6d841253cb23702fbf11028557b1ebdc9a116f010f5f7a299805d101ab73b1d4`|
|환경공학개론|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`32234444223123114342`|`41a30d41bed2a55c38915ede9b0594c2b6ac08f0a87ff60d96d0b77f4b7defd5`|
|회계학|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43122144421423232431`|`afdfc10d33f631a51fcff13d18c046398b1990c27ab5e4a7e5952242cb4cfd83`|
|회계학|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`34232424134333114422`|`71b169691b7f47ccad8b2aa0fb6b6fbb3adb2b7659863285fd422b151a194e67`|
|간호관리|지방직 D|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`23314121242243241343`|`0825d479da9fdf53a72682a416710f4f8cf22b0bee95c93d22d83cbdf39fde40`|
|경제학개론|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`21243413242432312431`|`d1872f254904b82ec29c87f80f91c86b7e624747b10f6f86b3c6645e04aa0b30`|
|공중보건|지방직 D|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`42142444324133311243`|`30e4d5e1c2c5edde2501e6c7ebe1ed71b20f48bdfe7c72eb862009eedd02efbc`|
|공직선거법|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`41324422132423134141`|`60013fbc19f294646edc7652c27593bf4786bd619068578a647f4dec77ce060c`|
|관세법개론|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`14134242243322313334`|`01bc278a7ac2b3749fcaad842cfb77c666c053bdf3c5519b8999990f8216c577`|
|교정학개론|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43144211333122312342`|`a9bd30e3315872849bbb442dbf47567d63bda1ada16d34856ba659acae27e35d`|
|국제법개론|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`21241331424343224421`|`bf9adf58b05b8d6632af8064b915c752bbac52b1207ac351912eeb4db629bdee`|
|네트워크 보안|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`12443143123124443134`|`2ae7291f96f09e0bfc30310af6755e4bc022c8826cc9ceb11694f9cfad7d6333`|
|노동법개론|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32143412442134423313`|`be6590c0181a6a001081560f6da080b880e31453aad2c6c68fb53d5871ca0a80`|
|데이터베이스론|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43134332421314313422`|`9c77e3cead04b367bc056287a9a221d1587b22c8864832062122e1ff7f4b75eb`|
|무선공학개론|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`33441211431124224223`|`635c0dc9553848fbd80450a4a700d1fefca4e667811759e1cc6a8151800f9fac`|
|보건행정|지방직 D|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`13121342131433442411`|`42b8ff2bcd92caf953f429b4e4773e0218eef66d8964dc139f617f99f720232e`|
|세법개론|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`33211322432424143231`|`0e14f092e52ddc368f22ecde38b8a061767fa061cd31a216b600b08aa7411b44`|
|알고리즘|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43431344222133332121`|`672d6a6481151572e76d8a9f998b50da12cb133de1e345d764ce5d47b42cd6c5`|
|정보시스템 보안|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32111234324442424313`|`a35642055834ae33bcd8c299f9ab2414a56c5b181496095e3474d94d07eef99f`|
|조경계획 및 설계|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`13223221424434332131`|`2cc276f1ff4cd307c1217d4b1db5aa39b086086e56bb524bcbc9ee7f4bf6f1f2`|
|조경학|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`44244312411143213433`|`5d1006717f1b7ffa3d133ca4f59786ac3af466525f1cc44d24e976a70db6c1b2`|
|지방세법|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`12421124433433142343`|`92b4e797bd486a24234e8ec1d1ac75ff0aafa7d50a19d1b48fb76a0b6d594029`|
|지역사회간호|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`41341243242132433234`|`e01b69c863824943dec10dfb13b5f01b28df637d741909ade8f94befaf7ac0e3`|
|지적전산학개론|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`42412142324213344311`|`812faf4cd128e80d574077acce58852bda56f4a8c9d7d1cc2c8be82bf319ea11`|
|지적측량|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`22141343114424424332`|`fa7d0d9e779daddbfc6eb2393484e4e5a300a737b34c85c9061ef5ffccb4a5fb`|
|직업상담ㆍ심리학개론|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32423432231431212313`|`41541ba745509facb1c52d12203c2064f1333ab155caea0bd142366960f28e5d`|
|통계학개론|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`34321322221443411432`|`db2c11ba765c9c60676ff014ee0a81bc1ff62176dcd23f89754445bae04aa86a`|
|통신이론|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`31224221314344331112`|`f06565118a5da6d72c2dca05329a6f20517dc4b4bd25163fc9a653ff43e6e101`|
|형법|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43141334124222312334`|`0b471a4cfbd43499f36a707e885c3c5ad5eff6ee0b6b87067021562875b2a638`|
|형법총론|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43141334124221414323`|`e46cd4690430e0dd25c898d189ddaaa336dd813cf278e666834ebe6ebbcb82f4`|
|형사소송법|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32132344441412231131`|`eb76231c09f9e368cb70f422b778a01b33bdc19e2c7f08adcd114649a54c906f`|
|형사소송법개론|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32132344441413211412`|`fad77ef210162eaa765319ef62ce903b444e4485c387a1d32be70515c97537c0`|
|형사정책개론|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`12312432243322231314`|`699672c69c0e678302f7d03f3534873d29ed75b04e623d3894275ed5636993d5`|
|회계원리|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`43122134421423214331`|`c24257bc4488020ecc3eb113d91eb738ad45a500a2aed6c2d00444f6b3c6384d`|

## 문항별 법령·기준 검토 후보

발문에 표시된 명칭을 기준으로 묶었다. 선지·그림 안의 인용이나 생략된 명칭은 따로 확인한다. 시험일 시행본과 부칙을 대조한 뒤에만 해설을 확정한다.

|과목|시행처·시험일|문항|원문 표기|
|---|---|---|---|
|임업경영|국가직 2026-04-04|9|개발도상국 산림을 통한 온실가스 배출 감축 및 탄소 축적 증진 지원에 관한 법률|
|임업경영|국가직 2026-04-04|10|산림자원의 조성 및 관리에 관한 법률 시행규칙|
|임업경영|국가직 2026-04-04|11|공ㆍ사유림 경영계획 작성 및 운영요령|
|임업경영|국가직 2026-04-04|13, 14|국유림경영계획 작성 및 운영요령|
|임업경영|국가직 2026-04-04|18|수입되는 목재ㆍ목재제품의 합법벌채 판단 세부기준|
|임업경영|지방직 2026-06-20|15|국유림경영계획 작성 및 운영 요령|
|임업경영|지방직 2026-06-20|17|산림자원의 조성 및 관리에 관한 법률|
|환경공학개론|국가직 2026-04-04|8|대기환경보전법 시행규칙|
|환경공학개론|국가직 2026-04-04|10|토양환경보전법령|
|환경공학개론|지방직 2026-06-20|18|실내공기질 관리법 시행규칙|
|회계학|국가직 2026-04-04|17|지방자치단체 회계기준에 관한 규칙|
|회계학|국가직 2026-04-04|18|국가회계기준에 관한 규칙|
|간호관리|지방직 2026-06-20|12|의료법 시행규칙|
|간호관리|지방직 2026-06-20|17|간호법|
|공중보건|지방직 2026-06-20|7|정신건강증진 및 정신질환자 복지서비스 지원에 관한 법률|
|공중보건|지방직 2026-06-20|9, 10|감염병의 예방 및 관리에 관한 법률|
|공중보건|지방직 2026-06-20|11|지역보건법|
|공중보건|지방직 2026-06-20|12|의료법|
|공중보건|지방직 2026-06-20|13|국민건강증진법|
|공직선거법|국가직 2026-04-04|7, 19|공직선거법|
|관세법개론|국가직 2026-04-04|1, 2, 3, 4, 14, 19|관세법|
|관세법개론|국가직 2026-04-04|5, 6, 8, 9, 11, 13, 15, 16, 17, 20|관세법령|
|관세법개론|국가직 2026-04-04|7, 10, 12, 18|관세법 시행령|
|교정학개론|국가직 2026-04-04|1, 2, 4, 12, 14, 19|형의 집행 및 수용자의 처우에 관한 법령|
|교정학개론|국가직 2026-04-04|3, 6, 8, 10, 11, 13, 17|형의 집행 및 수용자의 처우에 관한 법률 시행규칙|
|교정학개론|국가직 2026-04-04|7, 9, 18|형의 집행 및 수용자의 처우에 관한 법률|
|노동법개론|국가직 2026-04-04|1, 2, 3, 4, 8, 12, 15|근로기준법|
|노동법개론|국가직 2026-04-04|6, 7, 16, 18, 19|노동조합 및 노동관계조정법|
|노동법개론|국가직 2026-04-04|9, 10, 11, 13|근로기준법령|
|노동법개론|국가직 2026-04-04|20|최저임금법령|
|보건행정|지방직 2026-06-20|14|의료법|
|보건행정|지방직 2026-06-20|16|노인복지법|
|세법개론|국가직 2026-04-04|1, 12, 19|국세기본법|
|세법개론|국가직 2026-04-04|2, 11, 16|법인세법령|
|세법개론|국가직 2026-04-04|3, 4, 6, 15|부가가치세법령|
|세법개론|국가직 2026-04-04|5, 17|국세징수법|
|세법개론|국가직 2026-04-04|7, 9|소득세법|
|세법개론|국가직 2026-04-04|8, 20|소득세법령|
|세법개론|국가직 2026-04-04|13|법인세법|
|세법개론|국가직 2026-04-04|14|종합부동산세법|
|세법개론|국가직 2026-04-04|18|국세기본법령|
|조경계획 및 설계|국가직 2026-04-04|4, 11|국토의 계획 및 이용에 관한 법률|
|조경계획 및 설계|국가직 2026-04-04|5|도시공원 및 녹지 등에 관한 법률|
|조경계획 및 설계|국가직 2026-04-04|10|자전거 이용 활성화에 관한 법령|
|조경계획 및 설계|국가직 2026-04-04|13|건축법령|
|조경계획 및 설계|국가직 2026-04-04|14|도시공원ㆍ녹지의 유형별 세부기준 등에 관한 지침|
|조경계획 및 설계|국가직 2026-04-04|18|환경영향평가서등 작성 등에 관한 규정|
|조경학|국가직 2026-04-04|4|도시숲ㆍ생활숲ㆍ가로수 조성ㆍ관리 기준|
|조경학|국가직 2026-04-04|6|도시농업의 육성 및 지원에 관한 법률|
|지방세법|지방직 2026-06-20|1, 3, 10, 11|지방세기본법|
|지방세법|지방직 2026-06-20|2, 4, 6, 8, 9, 12, 14, 16, 17, 18, 19|지방세법|
|지방세법|지방직 2026-06-20|5, 20|지방세법령|
|지방세법|지방직 2026-06-20|7|지방세징수법|
|지방세법|지방직 2026-06-20|13|지방세기본법령|
|지방세법|지방직 2026-06-20|15|지방세특례제한법|
|지역사회간호|지방직 2026-06-20|20|감염병의 예방 및 관리에 관한 법률|
|지적전산학개론|지방직 2026-06-20|6, 8|공간정보의 구축 및 관리 등에 관한 법률|
|지적전산학개론|지방직 2026-06-20|7|공간정보의 구축 및 관리 등에 관한 법률 시행령|
|지적측량|지방직 2026-06-20|1|공간정보의 구축 및 관리 등에 관한 법률 시행령|
|지적측량|지방직 2026-06-20|2, 3, 6, 10, 11|지적측량 시행규칙|
|직업상담ㆍ심리학개론|국가직 2026-04-04|19|진로교육법|
|형법|국가직 2026-04-04|9|형법|
|형법총론|국가직 2026-04-04|9, 14|형법|
|형사소송법|국가직 2026-04-04|10|형사소송법|
|형사소송법개론|국가직 2026-04-04|10, 14|형사소송법|
|형사정책개론|국가직 2026-04-04|5, 12, 15|소년법|
|형사정책개론|국가직 2026-04-04|6|치료감호 등에 관한 법률|
|형사정책개론|국가직 2026-04-04|7|전자장치 부착 등에 관한 법률|
|형사정책개론|국가직 2026-04-04|12, 13|보호소년 등의 처우에 관한 법률|
|형사정책개론|국가직 2026-04-04|16|특정중대범죄 피의자 등 신상정보 공개에 관한 법률|
|형사정책개론|국가직 2026-04-04|17|범죄 피해자 보호법|
|형사정책개론|국가직 2026-04-04|19|성폭력범죄의 처벌에 관한 특례법|
|형사정책개론|국가직 2026-04-04|20|스토킹범죄의 처벌 등에 관한 법률|

## 수록 전 확인 사항

- 2026 국가직 파일명 건죽구조는 HWPX 본문 표제에서 건축구조를 확인했다. 직업상담·심리학개론의 가운뎃점 표기를 검색에만 정규화했다.
- 지방직 회계학은 출제 범위 표기를 재검토한다.
- 일반·개론·총론 과목은 구분한다. 본문 검토 전에는 동일 과목 확정이나 앱 수록, 채점 승인을 하지 않는다.

## 추가 원본 조사

**별도 조사 28과목** — 헌법, 경제학, 재정학, 노동법, 경영학, 통계학, 국제법, 국제정치학, 민법, 민사소송법, 경찰학, 형사법, 소방학개론, 소방관계법규, 응급처치학개론, 우편일반, 예금일반, 보험일반, 컴퓨터일반 및 기초영어, 회계학(감사), 세법, 관세법, 교정학, 지방재정론, 지방자치론, 자연과학개론, 물리학개론, 생물.

7급·경찰·소방·계리 등 해당 시험별 공개 범위와 원본을 조사한다. 생물학개론을 생물로 대체하지 않는다.

## 재현 방법

앱 자료 생성 후 `.venv/bin/python scripts/mobile_subject_gaps.py --check`로 이 목록을 대조한다. 2026년 원본 목록의 각 파일과 정답 PDF를 SHA-256으로 확인한다. 9급은 같은 연도·시행처의 앱 응용역학 책형을 기준으로 파일명과 정답 행을 연결한다. 원본 목록에 이용허락 확인이 남은 파일은 수록 전 별도 확인한다.
