# 공:부 앱 API

Flutter용 Cloudflare Worker와 D1이다. 기존 Sites 웹 Worker·D1 및 관리자 대시보드 DB와 분리한다. Flutter는 계속 SQLite로 오프라인 학습하며, 서버 주소를 넣어 빌드한 앱만 접속한다. 아래 내용은 소스 기준이며, 새 동기화 API와 `0002_item_sync.sql`은 2026-12-30에 **개발 환경에만** 배포했다. 운영은 이전 버전이다.

## 환경

| 환경 | Worker | D1 | API 주소 |
|---|---|---|---|
| 개발 | `gongbu-api-dev` | `gongbu-dev` | `https://gongbu-api-dev.cloudflare-control-room.workers.dev` |
| 운영 | `gongbu-api` | `gongbu-prod-us` (저장 지역 미국 고정) | `https://gongbu-api.cloudflare-control-room.workers.dev` |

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

운영 DB는 2026-12-30에 `gongbu-prod-us`로 바꿨다. 저장 지역 제한(`--jurisdiction us`)은 DB를 만들 때만 정할 수 있다. 표를 만들고 마이그레이션까지 적용했지만 **배포된 운영 Worker는 아직 이전 `gongbu-prod`(APAC)를 쓴다.** 다음 운영 배포 때 전환된다. 그때 별도 저장소인 관리자 대시보드에 등록된 운영 DB ID도 새 ID로 바꿔야 한다. 이전 DB는 이용자 0명이며 지우지 않고 남겨 두었다.

매일 03:17(한국 시각) 예약 실행이 730일 동안 로그인·동기화가 없는 계정을 한 번에 50개까지 지운다. `sync_accounts.updated_at`이 마지막 이용 시각이다. 개발은 2026-12-30에 배포했고 운영은 다음 배포부터 작동한다. 개발 DB에 넣은 가짜 계정 `cron-test-old`(3년 전)와 `cron-test-new`로 첫 예약 실행을 확인한 뒤 남은 `cron-test-new`를 지운다. 로그에는 삭제한 개수만 남긴다.

## Google·Apple 인증 설정 대기

개발 환경에는 Google Web·Android Client ID를 등록했다. Apple과 운영 환경은 비어 있으며 `GET /v1/config`가 `enabled:false`로 표시하고 개인 API는 잠겨 있다. 개발용 가짜 계정이나 인증 우회는 운영에 포함하지 않는다.

1. **Google:** Google Cloud 프로젝트에서 동의 화면과 OAuth 클라이언트를 생성한다. Flutter Android의 패키지명·서명 인증서 SHA와 iOS Bundle ID를 등록하고, 앱에서 요청하는 서버용 Client ID를 확정한다. 승인할 ID만 환경별 `GOOGLE_CLIENT_IDS`에 쉼표로 구분해 기록한다.
2. **Apple:** Apple Developer에서 최종 Bundle ID에 Sign in with Apple 기능을 활성화한다. 웹/Android 로그인도 제공하면 Services ID·도메인·리턴 URL을 별도 등록한다. 승인할 Bundle ID/Services ID를 `APPLE_CLIENT_IDS`에 기록한다. 현재 임시 앱 ID를 최종 ID로 간주하지 않는다.
3. 개발 환경부터 재배포하고 실제 SDK에서 발급한 ID 토큰으로 검증한다. Apple 로그인과 Apple 자격 상태 확인은 후속 작업이다.

이 ID들은 공개 식별자다. 비밀키·Client Secret·사용자 토큰은 소스에 넣지 않는다. 앱은 SDK가 발급한 단기 **ID 토큰**을 `POST /v1/session`에 한 번 보내고, 이후 요청에는 서버가 발급한 앱 세션 토큰을 쓴다. 세션은 마지막 사용 후 90일 동안 유지되며 서버에는 해시만 저장한다. Apple 웹 인증 코드 교환은 이 API에서 아직 제공하지 않는다.

JWT는 `jose`로 고정된 Google·Apple 공개키, RS256 서명, issuer, 허용 audience, 만료·발급 시각·subject를 검증한다. 이메일로 Google/Apple 또는 기존 Sites 계정을 자동 연결하지 않는다. 기존 웹 계정과의 연결은 별도 검증 절차가 필요하다. 관리자 대시보드의 Cloudflare Access는 앱 사용자 로그인에 재사용하지 않는다.

## API

모든 응답은 `no-store`. 요청 ID만 진단에 사용하며 토큰·요청 본문·사용자 식별자를 로그에 남기지 않는다. 네이티브 앱은 Origin 헤더 없이 호출할 수 있다. 웹 연동이 필요하면 `ALLOWED_ORIGINS`에 정확한 HTTPS 출처를 등록하며 와일드카드는 사용하지 않는다. 지금은 [삭제 페이지](../mobile/privacy-site/README.md)의 `https://david0305mc.github.io`만 등록했다(개발 배포 완료, 운영 배포 전).

| 경로 | 인증 | 응답 |
|---|---|---|
| `GET /healthz` | 공개 | Worker 실행 상태·환경·버전 |
| `GET /readyz` | 공개 | D1 바인딩과 스키마 버전 확인 |
| `GET /v1/config` | 공개 | 제공자 활성화 여부·동기화 형식·용량 제한 |
| `POST /v1/session` | Google·Apple ID 토큰 | `account`, `provider`, 앱 세션 `token`, `expiresAt` |
| `POST /v1/session/end` | 앱 세션 | 이 기기의 세션 종료 |
| `GET /v1/me` | 앱 세션 | 서버가 검증한 `account`와 제공자 |
| `POST /v1/sync` | 앱 세션 | 바뀐 항목 저장과 다른 기기의 변경 받기 |
| `POST /v1/account/delete` | 앱 세션 | 계정, 모든 세션, 학습 기록 삭제 |
| `POST /v1/account/delete-by-login` | Google·Apple ID 토큰 | 앱 없이 웹 페이지에서 삭제. 계정이 없으면 만들지 않고 `deleted:false` |

동기화 요청 예시(설명용 데이터):

```json
{
  "cursor": 12,
  "generation": "이전 응답의 값, 처음에는 null",
  "items": [
    {"item": "star:문항-ID", "value": true, "changedAt": 1798600000000},
    {"item": "star:다른-문항-ID", "value": null, "changedAt": 1798600001000}
  ]
}
```

응답은 `account`, `generation`, `serverTime`, `more`, `cursor`, `items`다. `more`가 `true`면 새 `cursor`로 이어서 요청한다.

- 항목마다 `changedAt`이 더 늦은 값만 남는다. 같은 요청을 다시 보내도 결과가 같다. 서버 시각보다 60초 넘게 앞선 시각은 줄여서 저장한다.
- `value: null`은 삭제 표시다. 다른 기기가 받을 수 있도록 남겨 둔다.
- 계정을 지우고 다시 만들면 `generation`이 달라진다. 이전 위치로 요청하면 `409 RESYNC_REQUIRED`를 받고 앱이 처음부터 다시 보낸다.
- `points:<날짜>`는 문항 코드 목록이며 나중 값으로 바꾸지 않고 합집합으로 더한다. `null`은 거부한다.
- 한 번에 500개·600,000바이트, 하루 30,000개까지 받는다. 넘으면 `413`이나 `400`, `429`를 돌려준다.
- 이름과 이메일은 저장하지 않는다. 허용하지 않은 항목이나 형식은 `400 INVALID_SYNC`로 거절한다.

이전 스냅샷 방식의 `/v1/sync/pull`, `/v1/sync/push`는 없앴다. 공개된 앱이 쓴 적은 없다. 관련 테이블은 데이터 확인 없이 지우지 않도록 남겨 두었다. 앱의 동작은 [ACCOUNT_MERGE.md](../mobile/ACCOUNT_MERGE.md)를 따른다.

## 검증 범위

Node의 실제 SQLite에 마이그레이션을 적용해 계정 격리·늦은 변경 우선·중복 전송·동시 요청·계정 삭제를 검증하고, 로컬에서 서명한 JWT로 서명/issuer/audience/만료 거부를 검증한다. `tests/local-server.mjs`는 앱 테스트가 이 컴퓨터에서만 쓰는 서버로, 가짜 로그인을 받으므로 배포하지 않는다. 배포 후에는 두 환경의 health·D1 ready·미인증 거부를 확인한다. 개발 환경에서 실제 Google 로그인과 동기화를 Android 에뮬레이터로 확인했다. Apple 로그인과 실물 기기는 아직 확인하지 않았다.
