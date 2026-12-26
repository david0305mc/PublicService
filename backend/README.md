# 공:부 앱 API

Flutter용 Cloudflare Worker와 D1이다. 기존 Sites 웹 Worker·D1 및 관리자 대시보드 DB와 분리한다. Flutter는 계속 SQLite로 오프라인 학습하며, 이 서버를 추가한 것만으로 앱이 기록을 업로드하지 않는다.

## 환경

| 환경 | Worker | D1 | API 주소 |
|---|---|---|---|
| 개발 | `gongbu-api-dev` | `gongbu-dev` | `https://gongbu-api-dev.cloudflare-control-room.workers.dev` |
| 운영 | `gongbu-api` | `gongbu-prod` | `https://gongbu-api.cloudflare-control-room.workers.dev` |

소스: `backend/src/`, DB 변경: `backend/migrations/`, 환경·바인딩: `backend/wrangler.jsonc`. `DB` 바인딩으로 D1을 호출하며 Cloudflare 관리 API 토큰을 사용하지 않는다. 개발 DB에만 실험 데이터를 넣는다.

```sh
cd backend
npm ci
npm run check
npm test
npm run build

# 최초 실행 또는 새 마이그레이션 추가 시
npm run db:local
npm run dev

# 로그인된 Cloudflare CLI에서 개발 환경 검증 후 운영 반영
npm run db:dev
npm run deploy:dev
npm run db:prod
npm run deploy:prod
```

현재 저장소에서 사용하는 Wrangler를 유지한다. 필요하면 `WRANGLER_SEND_METRICS=false`, `WRANGLER_HIDE_BANNER=true`, `CLOUDFLARE_AUTH_USE_KEYRING=true`를 명령 환경에 설정한다. 적용한 SQL은 수정하지 않고 다음 번호 마이그레이션을 추가한다. 배포는 DB를 초기화하지 않는다. `wrangler deploy`는 코드와 설정을 반영하므로 콘솔에서 변경한 공개 환경값도 `wrangler.jsonc`와 일치시킨다.

## Google·Apple 인증 설정 대기

두 제공자의 Client ID를 아직 발급하지 않아 초기 환경값은 비어 있다. `GET /v1/config`가 두 제공자 모두 `enabled:false`로 표시하며, 개인 API는 잠겨 있다. 개발용 가짜 계정이나 인증 우회는 운영에 포함하지 않는다.

1. **Google:** Google Cloud 프로젝트에서 동의 화면과 OAuth 클라이언트를 생성한다. Flutter Android의 패키지명·서명 인증서 SHA와 iOS Bundle ID를 등록하고, 앱에서 요청하는 서버용 Client ID를 확정한다. 승인할 ID만 환경별 `GOOGLE_CLIENT_IDS`에 쉼표로 구분해 기록한다.
2. **Apple:** Apple Developer에서 최종 Bundle ID에 Sign in with Apple 기능을 활성화한다. 웹/Android 로그인도 제공하면 Services ID·도메인·리턴 URL을 별도 등록한다. 승인할 Bundle ID/Services ID를 `APPLE_CLIENT_IDS`에 기록한다. 현재 임시 앱 ID를 최종 ID로 간주하지 않는다.
3. 개발 환경부터 재배포하고 실제 SDK에서 발급한 ID 토큰으로 검증한다. Flutter 로그인 SDK, 안전한 자격 정보 저장, 로그인 해제·계정 삭제·Apple 자격 상태 확인은 후속 앱 작업이다.

이 ID들은 공개 식별자다. 비밀키·Client Secret·사용자 토큰은 소스에 넣지 않는다. 이 API의 1차 인증은 SDK가 발급한 단기 **ID 토큰**을 HTTPS `Authorization: Bearer <ID_TOKEN>`로 보내는 방식이다. 자체 장기 세션·자동 갱신 토큰은 발급하지 않는다. SDK에서 만료 토큰을 갱신/재인증해야 한다. Apple 웹 인증 코드 교환은 이 API에서 아직 제공하지 않는다.

JWT는 `jose`로 고정된 Google·Apple 공개키, RS256 서명, issuer, 허용 audience, 만료·발급 시각·subject를 검증한다. 이메일로 Google/Apple 또는 기존 Sites 계정을 자동 연결하지 않는다. 기존 웹 계정과의 연결은 별도 검증 절차가 필요하다. 관리자 대시보드의 Cloudflare Access는 앱 사용자 로그인에 재사용하지 않는다.

## API

모든 응답은 `no-store`. 요청 ID만 진단에 사용하며 토큰·요청 본문·사용자 식별자를 로그에 남기지 않는다. 네이티브 앱은 Origin 헤더 없이 호출할 수 있다. 웹 연동이 필요하면 `ALLOWED_ORIGINS`에 정확한 HTTPS 출처를 등록하며 와일드카드는 사용하지 않는다.

| 경로 | 인증 | 응답 |
|---|---|---|
| `GET /healthz` | 공개 | Worker 실행 상태·환경·버전 |
| `GET /readyz` | 공개 | D1 바인딩과 스키마 버전 확인 |
| `GET /v1/config` | 공개 | 제공자 활성화 여부·동기화 형식·용량 제한 |
| `GET /v1/me` | 필요 | 서버가 검증한 `account`와 제공자 |
| `GET /v1/sync/pull` | 필요 | 계정 자신의 `revision`, `state`, `updatedAt` |
| `POST /v1/sync/push` | 필요 | 계정 자신의 새 revision 또는 충돌 |

저장할 JSON 예시(설명용 데이터이며 사용자 기록이 아님):

```json
{
  "account": "GET /v1/me가 반환한 계정 ID",
  "baseRevision": 0,
  "deviceId": "기기별-무작위-ID",
  "mutationId": "전송-작업별-UUID",
  "state": {
    "version": 1,
    "settings": {},
    "progress": {},
    "attempts": [],
    "bookmarks": []
  }
}
```

예시의 deviceId는 설명용이며 실제 값은 UUID 등 영문·숫자·`:_-` 조합으로 생성한다. state는 기존 공:부 백업 version 1을 보존하는 **스냅샷**이다. 최초 버전은 개별 이벤트 스트림을 구현하지 않는다. 진행 중 화면(`session`, `mobileSession`, 미완료 mock)은 업로드에서 제외한다. 서버는 학습 이력을 보관하며 점수·보상의 신뢰 근거로 사용하지 않는다.

### Flutter 동기화 구현 시 지킬 순서

1. SQLite에 먼저 기록한다. 네트워크 오류로 로컬 학습을 실패시키지 않는다.
2. 로그인 계정별로 대기 작업·revision·기기 ID를 분리한다. 계정을 바꿨을 때 다른 사용자의 대기 기록을 전송하지 않는다.
3. pull 후 로컬 기록과 병합한다. 풀이 ID로 중복을 제거하고, 북마크 삭제/설정은 수정 시각을 보존한다. 서버는 자동 병합하지 않는다.
4. 병합 결과를 `baseRevision`과 함께 push한다. 성공 전까지 동일 작업의 mutationId와 본문을 보존한다.
5. 네트워크 재시도는 같은 mutationId·본문을 사용한다. `409 REVISION_CONFLICT`는 다시 pull·병합한 후 새 mutationId로 전송한다. revision만 바꿔 덮어쓰지 않는다.
6. `401`은 SDK 토큰 갱신/재로그인, `503 AUTH_NOT_CONFIGURED`는 서버 로그인 설정 대기, `413`은 서버 제한 초과다. 로컬 원본과 백업을 유지한다.

스냅샷 최대 1 MiB, 요청 본문 최대 1,200,000바이트다. 더 큰 기기 백업도 자동 분할되지 않는다. 동기화 영수증은 중복 방지를 위해 유지한다. 서비스 규모가 커지면 보존 기간·데이터 정리·계정 삭제·요청 제한을 정책과 함께 확장한다.

## 검증 범위

Node의 실제 SQLite에 마이그레이션을 적용해 격리·덮어쓰기 충돌·중복 전송·동시 요청을 검증하고, 로컬에서 서명한 JWT로 서명/issuer/audience/만료 거부를 검증한다. 배포 후에는 두 환경의 health·실제 D1 ready·미인증 거부를 확인한다. 실제 Google/Apple 계정 로그인과 Flutter 자동 동기화는 Client ID 발급·앱 구현 전에는 완료된 것으로 간주하지 않는다.
