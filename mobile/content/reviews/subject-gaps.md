# 공무원 미수록 과목 대조표

신규 과목 작업 대상은 2026년 시행 시험에 한정한다. 기존 수록 자료는 보존한다.

앱 `mobile-262a9f81a8896c4e8153` 기준. 공식 문항이 없는 67과목은 기존 77과목에서 갱신한 결과다. 이 중 39과목은 국가직·지방직 9급 정기시험 문제지와 정답표가 대응한다. 나머지 28과목은 2026년 자료를 별도로 확인해야 한다.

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

아래 48건은 과목·시행처·연도 조합 수다. 같은 회차의 파일 형식과 책형은 중복 집계하지 않았다. 추가선발·교육청 시험은 제외했다. —는 이번 범위에서 대응 자료를 찾지 못했다는 뜻이다.

|순서|과목|앱 ID|국가직|지방직|조합 수|
|---:|---|---|---|---|---:|
|1|임업경영|`management`|2026|2026|2|
|2|공업화학|`industrialchemistry`|2026|2026|2|
|3|안전관리론|`safety`|2026|2026|2|
|4|재난관리론|`disaster`|2026|2026|2|
|5|전자공학개론|`electronics`|2026|2026|2|
|6|화학|`chemistry`|2026|2026|2|
|7|화학공학일반|`chemicalengineering`|2026|2026|2|
|8|환경공학개론|`engineering`|2026|2026|2|
|9|회계학|`accounting`|2026|2026|2|
|10|간호관리|`nursing`|—|2026|1|
|11|경제학개론|`economicsintro`|2026|—|1|
|12|공중보건|`publichealth`|—|2026|1|
|13|공직선거법|`election`|2026|—|1|
|14|관세법개론|`customs`|2026|—|1|
|15|교정학개론|`corrections`|2026|—|1|
|16|국제법개론|`international`|2026|—|1|
|17|네트워크 보안|`network`|2026|—|1|
|18|노동법개론|`laborintro`|2026|—|1|
|19|데이터베이스론|`database`|2026|—|1|
|20|무선공학개론|`wireless`|2026|—|1|
|21|보건행정|`health`|—|2026|1|
|22|세법개론|`tax`|2026|—|1|
|23|알고리즘|`algorithms`|2026|—|1|
|24|정보시스템 보안|`systemsecurity`|2026|—|1|
|25|조경계획 및 설계|`landscapeplan`|2026|—|1|
|26|조경학|`landscape`|2026|—|1|
|27|지방세법|`localtax`|—|2026|1|
|28|지역사회간호|`communitynursing`|—|2026|1|
|29|지적전산학개론|`cadastralcomputing`|—|2026|1|
|30|지적측량|`cadastralsurvey`|—|2026|1|
|31|직업상담ㆍ심리학개론|`counseling`|2026|—|1|
|32|통계학개론|`statisticsintro`|2026|—|1|
|33|통신이론|`communications`|—|2026|1|
|34|형법|`criminal`|2026|—|1|
|35|형법총론|`criminalgeneral`|2026|—|1|
|36|형사소송법|`procedure`|2026|—|1|
|37|형사소송법개론|`procedureintro`|2026|—|1|
|38|형사정책개론|`criminology`|2026|—|1|
|39|회계원리|`accountingprinciples`|2026|—|1|

## 시험지별 검토 대기 목록

문제지 표제·번호와 최종정답 20칸을 기계 대조했다. 정답 후보는 지면 대조용이며 앱 채점에는 사용하지 않는다. 문제지 해시로 원본 목록을 검색한다. 회계학의 범위 표기는 추가 확인한다.

|과목|시행처·책형|정답표|1~20번 대조 후보|문제지 SHA-256|
|---|---|---|---|---|
|임업경영|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`32233221333311144124`|`b1868098aef0104b55de08842d2ef4f134d040da0764794470535a504f0e82ff`|
|임업경영|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`14143231234441233234`|`d9f9b8b64c6c0ec263afeb5cc09ed61e46439229ee844a8303f5e6b9cf9bb6bb`|
|공업화학|국가직 가|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`31212141331244344123`|`a517cecc0b27f2cd9625d7b89d7faa31be80e36e7b0c3f4efa2a5e7151ea7ce5`|
|공업화학|지방직 D|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`21413333414242232214`|`845fa2730355c487b84229e5a02d12aa7da5e2019dc1c6696aed1c4b020c19e4`|
|안전관리론|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`13134142211213423242`|`0e459940f1b5bc39092593a1f0c6350dd39d633501d596aa40a7c95aa7be3555`|
|안전관리론|지방직 D|[1쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`42411243143433211142`|`e3d6d110e9159b981742b329af259b98f095313a7e60207882d4cda27be6bdc5`|
|재난관리론|국가직 가|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`24314234321414314323`|`0bff844c7e1760228f6993f6df4b234c31f632518aa280ef4026aff962893dda`|
|재난관리론|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`43224122442113133144`|`2c4016e206826a5bd3d874febdcbec2fc771c223d8333d73b8d0621acff11881`|
|전자공학개론|국가직 가|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`22214114224311333323`|`d4fdfa15c697c2d45e1a9bb7257bac3214736b49648c78fdf8613f51b515f547`|
|전자공학개론|지방직 D|[2쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`42211431443432343141`|`ef97957a3433971220903454a0fcf991d3951734f632a3b96f279958ad175508`|
|화학|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`21422332121244243143`|`005db1f1f3bf0f56206495e3bb6352ee90f9dfff106611ad60412ab3d31eacd9`|
|화학|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`21432213244122111343`|`89205171aed43d2c4d0bbb36f5a6c9d3d83ac056946ac5daa2d1d234a14b4488`|
|화학공학일반|국가직 가|[4쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=5993)|`13341443123223143231`|`42773cb5b36cdb20e7d61a35ff5c9555ecc0040f6c4cb5b28d5e68f26882a1a0`|
|화학공학일반|지방직 D|[3쪽](https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId=6011)|`13132432123414432211`|`3fa1bc97e202c970d6b89bb66eccb4063dac319a405ef88f760249e26603de0d`|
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

## 수록 전 확인 사항

- 2026 국가직 파일명 건죽구조는 HWPX 본문 표제에서 건축구조를 확인했다. 직업상담·심리학개론의 가운뎃점 표기를 검색에만 정규화했다.
- 지방직 회계학은 출제 범위 표기를 재검토한다.
- 일반·개론·총론 과목은 구분한다. 본문 검토 전에는 동일 과목 확정이나 앱 수록, 채점 승인을 하지 않는다.

## 추가 원본 조사

**별도 조사 28과목** — 헌법, 경제학, 재정학, 노동법, 경영학, 통계학, 국제법, 국제정치학, 민법, 민사소송법, 경찰학, 형사법, 소방학개론, 소방관계법규, 응급처치학개론, 우편일반, 예금일반, 보험일반, 컴퓨터일반 및 기초영어, 회계학(감사), 세법, 관세법, 교정학, 지방재정론, 지방자치론, 자연과학개론, 물리학개론, 생물.

7급·경찰·소방·계리 등 해당 시험별 공개 범위와 원본을 조사한다. 생물학개론을 생물로 대체하지 않는다.

## 재현 방법

앱 자료 생성 후 `.venv/bin/python scripts/mobile_subject_gaps.py --check`로 이 목록을 대조한다. 2026년 원본 목록의 각 파일과 정답 PDF를 SHA-256으로 확인한다. 9급은 같은 연도·시행처의 앱 응용역학 책형을 기준으로 파일명과 정답 행을 연결한다. 원본 목록에 이용허락 확인이 남은 파일은 수록 전 별도 확인한다.
