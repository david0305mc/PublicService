# 문제 파일 시험별 분리 설계

작성: 2026-12-30. 상태: 4단계까지 구현하고 사용자가 휴대전화에서 동작을 확인했다. 시작 시간과 메모리는 수치로 재지 않았다. 앱은 시작할 때 목록만 읽는다. 기준 자료는 `mobile-fb16ccab9cf70ce645a5`(10,300문항)다.

## 결론

- 앱을 켤 때는 **목록 파일(`index.json`) 하나만** 읽는다. 문항 번호, 시험, 과목, 정답, 미리보기가 들어 있다.
- 지문·선지·해설은 **시험/과목별 본문 파일**로 나누고, 문제를 열 때 읽는다.
- 문항 ID, 채점 버전, 시험지 ID를 그대로 쓰므로 SQLite 기록과 백업은 변환하지 않는다.
- 모든 파일은 지금처럼 APK에 담는다. 오프라인 학습이 유지되고 서버도 필요 없다.

## 지금의 문제

`QuestionBank.load()`는 `assets/bank/questions.json` 전체를 읽는다. 운전면허만 볼 사람도 모든 시험의 지문을 메모리에 올리게 된다.

임시 폴더에서 새 구조를 만들어 비교한 결과다. 시간과 메모리는 Mac에서 `jsonDecode`만 잰 값이다. 휴대전화에서는 아직 재지 않았다.

| 파일 | 크기 | 읽는 시간 | 메모리 증가 |
|---|---:|---:|---:|
| 현재 `questions.json` | 58.0MB | 약 315ms | 약 113MB |
| 목록 파일(미리보기 제외) | 1.7MB | 약 13ms | 약 14MB |
| 가장 큰 과목 본문 | 1.5MB | 약 6ms | 약 4MB |

80자 미리보기를 포함한 실제 목록 파일은 2.9MB다.

본문 파일을 모두 합치면 29.3MB다. 앱이 쓰지 않는 검수용 필드(`original`, `references` 등)와 중복 필드를 빼기 때문이다. 이 정보는 저작 원본에 그대로 남는다. gzip 기준으로는 6.3MB에서 약 5.3MB로 줄어 **APK 크기는 크게 달라지지 않는다.** 주된 효과는 시작 시간과 메모리다.

## 나누는 단위

| 단위 | 파일 수 | 가장 큰 파일 | 판단 |
|---|---:|---:|---|
| 시험별 | 11 | 9.3MB | 한 과목만 풀어도 국가직 9급 전체를 읽는다 |
| **시험 + 과목** | **182** | **1.5MB** | **채택** |
| 시험지별 | 446 | 0.3MB | 과목 검색과 섞어 풀기에서 여는 파일이 많다 |

폴더는 시험별이므로 시험 단위 관리도 가능하다. 예를 들어 일반행정 9급의 본문은 다 합쳐 7.8MB, 7급 PSAT은 0.4MB다.

```text
assets/bank/
  manifest.json                 전체 버전, 파일별 해시와 문항 수, 이미지 해시
  index.json                    항상 읽음
  packs/
    national/korean.json        국가직 9급 국어
    local/law.json              지방직 9급 행정법
    national7/economics.json    국가직 7급 경제학
    psat7/verbal.json
    realtor-stage1/realtor-civil.json
    sample/korean.json          자체 예제
  images/...                    현재 경로 유지
```

폴더 이름은 기존 `examType`, 파일 이름은 `subjectId`를 쓴다. `examType`이 없는 자체 예제는 `sample`에 둔다. 지방직 8급은 현재 `local`에 속하며 그대로 둔다.

두 시험에 같은 문제가 있어도 합치지 않는다. 문항 ID와 기록이 서로 다르기 때문이다.

## 파일 내용

### index.json

기존 `subjects`, `programs`, `tracks`, `examRules`에 `papers`를 더한다. 시험지 안에서 같은 값은 시험지에 한 번만 적는다. 아래 시험지 공통 필드가 현재 모든 시험지 안에서 일정함을 확인했다.

```json
{
  "schemaVersion": 2,
  "contentVersion": "mobile-…",
  "papers": [{
    "examId": "national-9-2026", "subjectId": "korean", "booklet": "가",
    "examType": "national", "examName": "국가직 9급", "year": 2026,
    "kind": "official", "sourceUrl": "…", "answerSourceUrl": "…",
    "questions": [{
      "id": "…", "number": 1, "unit": "…", "answer": 2, "preview": "…"
    }]
  }]
}
```

- **시험지:** 위 필드와 `programId`, `profileId`, `source`, `examDate`, `answerPublished`, `license`, `licenseUrl`, 원본·정답 해시
- **문항:** 위 필드와 `subjectNumber`, `gradingRevision`, `contentRevision`, `acceptedAnswers`, `voided`, `points`, `answerLabelsOnly`
- **문항 표시값:** `structured`는 구조화 본문(`content`)이 있다는 뜻이다. `partialReview`는 검토 대기의 근거로, `subject`(과목) 또는 `paper`(시험지)다. 자료실은 두 값을 모두, 모의고사는 `subject`만 검토 대기로 본다.
- **시험지 전체가 같은 표시값:** 한 시험지의 모든 문항이 `answerLabelsOnly`, `structured`, `partialReview` 중 같은 값을 가지면 시험지에 한 번만 적는다. 앱은 시험지 값을 문항에 합쳐 읽으므로 읽는 코드는 그대로다. 18,888문항 기준 목록이 5.54MB에서 4.93MB로 줄었다(2026-12-31). 한도를 10MB로 올린 뒤에도 앱 시작 때 읽는 양을 줄이려고 유지한다.
- **순서:** `order`는 `[시험지 위치, 이어지는 문항 수]` 목록이다. 문항이 끊겨 있는 시험지 2개까지 기존 순서로 복원한다.
- 개정 번호 1처럼 기본값인 항목은 생략한다. 읽을 때 기본값을 채운다.

정답을 목록에 두는 이유는 두 가지다. 복습 대상과 시험지 진도는 정답 유무로 계산한다. 또한 시간이 끝난 모의고사는 앱을 켤 때 본문 없이 채점해야 한다.

### packs/{examType}/{subjectId}.json

문항 ID를 키로 `bodyHtml`, `optionsHtml`, `solutionHtml`, `explanation`, `choiceNotes`, `review`, `prompt`, `text`를 둔다. 파일 머리에 `schemaVersion`과 `contentVersion`을 넣고, 목록과 버전이 다르면 열지 않는다.

## 앱 코드 변경

`Question`은 목록 정보로 만들고 본문은 나중에 붙인다. `byId`, `papers`, `paperById`는 계속 바로 쓸 수 있다.

```dart
class QuestionBank {
  static Future<QuestionBank> load();                 // index.json만
  Future<void> ensureLoaded(Iterable<Question> qs);   // 필요한 본문만
  static Future<QuestionBank> loadAll();              // 콘텐츠 테스트용
}
```

- 같은 파일을 동시에 요청하면 한 번만 읽는다.
- 최근에 쓴 본문을 기본 8개까지 보관한다. 풀이 중인 문항의 본문은 제거하지 않는다.
- 본문을 읽지 않은 문항에서 `body`나 `options`를 부르면 빈 값 대신 오류를 낸다. 불러오기 누락을 테스트에서 찾기 위해서다.
- 읽기에 실패하면 학습 기록을 바꾸지 않고 다시 시도 버튼을 보여 준다.

| 기능 | 필요한 자료 | 변경 |
|---|---|---|
| 홈, 자료실, 책장, 진도 | 목록 | 없음 |
| 오답, 복습, 즐겨찾기 목록 | 목록 | 제목을 `prompt`에서 `preview`로 |
| 모의고사 목록과 채점 | 목록 | 없음 |
| 새 풀이, 시험지 열기, 이어 풀기 | 본문 | 화면을 열기 전에 `ensureLoaded` |
| 모의고사 시작, 재개, 결과 해설 | 본문 | 화면을 열기 전에 `ensureLoaded` |
| 지문 검색 | 본문 | 아래 참고 |

**지문 검색:** 검색 범위를 고른 과목·시행처로 제한하고, 고르지 않았으면 내 시험으로 제한한다. 내 시험도 없으면 단원과 미리보기만 찾는다. 입력이 0.35초 멈추면 해당 본문을 차례로 읽고, 검색에 쓴 본문은 메모리에 남기지 않는다. 전체 시험을 한꺼번에 검색하는 기능은 없어진다. 단원과 미리보기는 목록만으로 바로 검색된다.

## 기존 기록 보존

다음 값은 바꾸지 않는다.

- 문항 ID, `gradingRevision`, `contentRevision`
- 시험지 ID `{examId}::{subjectId}::{booklet}`와 모의고사 ID
- `trackId`, `programId`, SQLite 스키마, 백업 형식

따라서 풀이, 즐겨찾기, 이어 풀기, 백업은 변환 없이 이어진다. 본문을 아직 읽지 않은 상태를 "문항이 변경됨"으로 처리하면 안 된다. 이어 풀기 가능 여부는 목록의 ID와 채점 버전으로만 판단한다.

5급 문항도 기존 기록을 위해 유지한다. 열지 않으면 본문을 읽지 않으므로 부담은 목록 크기뿐이다.

## 생성과 검증

저작 원본(`mobile/content/`)은 나누지 않는다. `export-mobile.mjs`의 출력만 바꾸므로 문항 수록 작업 방식은 그대로다. 콘텐츠 버전 계산도 유지한다.

함께 바꿀 파일은 다음과 같다.

- `scripts/export-mobile.mjs`: 목록, 본문, 매니페스트 생성과 `--check`, `pubspec.yaml` 폴더 등록. 없어진 과목의 옛 파일도 지운다.
- `scripts/verify-mobile-apk.py`: 파일별 해시, 문항 수, 이미지 목록 검사
- `scripts/mobile_subject_gaps.py`: 생성본 대신 새 목록에서 과목 확인
- `QuestionBank.load()`를 쓰는 테스트: 본문을 검사하면 `loadAll()` 사용

필수 검사는 다음과 같다.

1. 목록과 본문의 문항 ID가 정확히 일치하고 중복이 없다.
2. 다시 합친 문항의 정답, 개정 번호, 본문, 해설이 분리 전과 모두 같다.
3. 시험지와 모의고사의 ID와 문항 순서가 분리 전과 같다.
4. 이전 버전의 기록과 백업으로 이어 풀기, 복습, 만료 모의고사 채점이 된다.
5. 목록 파일이 10MB(2026-12-31 사용자 승인으로 5MB에서 상향), 본문 파일 하나가 3MB를 넘으면 생성을 실패시킨다.

## 작업 순서

각 단계는 따로 커밋하고, 단계가 끝날 때마다 앱이 정상 동작해야 한다.

1. **생성기 (완료):** `scripts/mobile-bank-split.mjs`가 새 파일을 기존 `questions.json`과 함께 만들고, 생성할 때마다 다시 합쳐 원래 문항과 비교한다. 검사 1·2·5와 문항 순서를 확인했다. 시험지·모의고사 ID는 2단계에서 확인했다.
2. **읽기 전환 (완료):** `packs/` 폴더를 `pubspec.yaml`에 등록하고 앱이 새 파일을 모두 읽는다. `mobile/test/bank_split_test.dart`가 앱 코드로 분리 전후의 문항, 시험지, 모의고사, 저장 기록을 비교한다. 검수용 필드를 보는 테스트는 `mobile/test/unsplit_bank.dart`로 `questions.json`을 읽는다.
3. **필요할 때 읽기 (완료):** 학습을 시작할 때 본문을 먼저 읽고 기록을 저장한다. 풀이·모의고사·결과 화면은 `mobile/lib/question_text.dart`의 공통 화면이 본문을 읽고, 열려 있는 동안 메모리에 유지한다. 실제 생성 파일로 확인하는 `mobile/test/lazy_text_test.dart`가 검사 4와 읽기 실패·재시도·검색 범위를 다룬다.
4. **정리 (완료, 기기 측정 제외):** 앱 자산에서 `questions.json`을 뺐다. 비교 테스트용 전체 자료는 Git과 앱에서 제외되는 `mobile/.generated/questions.json`에 만든다. `scripts/verify-mobile-apk.py`는 목록·본문·이미지의 해시와 문항 ID, 예상하지 못한 파일을 검사한다. 실제 기기에서 시작 시간과 메모리를 재는 일은 남았다.

기기 측정에는 새 빌드가 필요하다. APK/AAB 빌드는 현재 중단 상태이므로 별도 승인을 받는다.

시험 선택 첫 화면과 여러 시험 등록은 이 작업에 포함하지 않는다. 분리가 끝난 뒤 별도로 진행한다.

## 새 시험을 넣을 때

`programs`에 시험, `tracks`에 과목 구성, `examRules`에 시간과 합격 기준을 등록하고 문항에 `examType`을 지정한다. 본문 파일은 자동으로 나뉜다. 시험마다 다음은 추가로 필요하다.

- **운전면허:** 문제은행 버전 표시, 영상 문제, 복수 정답 채점 방식이 필요하다. 현재 `acceptedAnswers`는 여러 답 중 하나만 골라도 정답이라는 뜻이라 "두 개 모두 고르기"에는 쓸 수 없다. 현재 검사는 문항 ID 삭제를 막으므로, 개정으로 빠진 문제에는 "출제 제외" 상태도 필요하다.
- **전기기사 등:** 파일 구조는 바꿀 것이 없다. 2026년 시행 시험만 작업하는 기준에 맞는 공식 문제를 확보할 수 있는지 먼저 확인한다.
