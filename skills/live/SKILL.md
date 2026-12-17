---
name: live
# Description is 391 chars, over check 16's 250-char WARN band, on purpose —
# measured, not preferred. Rationale: references/description-rationale.md
description: >-
  Verify a PR against the already-running dev app, proving the serving checkout
  really is the target commit. Use for /gh-verify:live, /devx:pr-verify-live, /devx-pr-verify-live,
  "머지된 PR 라이브 검증", "실행 중인 앱에서 내 PR 직접 확인해",
  "live-verify this PR". Do NOT use when there is no app to run and the proof must
  come from a fresh clone of the merge commit — that is gh-verify:merged.
  Read-only on source.
license: MIT
allowed-tools: Bash, Read, Grep, Glob, Write, AskUserQuestion, Agent
compatibility: { network: required }
metadata:
  model_recommendation:
    tier: opus
    reason: "live browser verification with self-refutation; a false positive files a wrong issue in another repo"
    claude: prefer
    non_claude: advisory-only
---

# gh-verify:live — Verify a PR against the running app

## Role

**올바른 체크아웃을 서빙 중인 앱에 붙어 · PR/이슈가 지정한 화면을 몰아 보며 · 기계 판독 가능한 단언으로 확인하고 · 자기 반증에서 살아남은 발견만 대상 레포의 신규 이슈로 넘긴다.** 막으려는 실패
클래스는 **화면은 멀쩡히 뜨는데 검증이 무효인 상태**(잘못된 체크아웃 · no-op 전환 · 오버레이에 가린 대상 · 일부 분기만 보고 전부 봤다는 착각) 하나다. 머지 직후가 주 용도지만 **미머지 PR
브랜치에도 쓴다**. 이슈 본문·라벨·메트릭은 `gh-issue:issue-create` 가 SSOT — 이 스킬은 **게이트만** 책임진다. 실측
출처: `references/provenance.md` · 6줄 공통 계약(유일한 사본): `references/verify-contract.md`.

## Help

If arg #1 is `-h`, `--help`, or `help`, output `references/help.md` verbatim and stop. No API calls, no browser.

## Step 1: Parse Args

Paste the Step 1 loader block from `references/shell-common-source.md`, then call `devx_pr_verify_live_parse "$@"` —
플래그 표는 `references/help.md`. On `help_requested=1` follow Help; on exit 2 print the stderr line and stop. Capture `pr`
`remote` `url` `api_url` `start_cmd` `matrix` `viewports` `locales` `issue_mode` `allow_remote_host` `post_comment`.
Record `START_TS=$(date +%s)`.

## Step 2: Resolve target + discover the environment (`references/discovery.md`)

- `discovery.md` §3 의 소스 블록(`DOTFILES_FORCE_INIT=1` 필수)으로 `_gh_pr_review_resolve_target_repo` ·
  `_gh_pr_review_resolve_pr_number` 를 쓴다; 브랜치가 `[gone]` 이면 커밋 → PR 역추적.
- **PR 번호가 나오면 첫 동작**: `gh pr view "$PR" --json state,mergeCommit,headRefOid,baseRefName,…` 를 `$PR_JSON`
  으로 1회 받고(Step 4 까지 재사용) `devx_pr_verify_live_serving_identity` 로 `TARGET_SHA=<sha> (source=…,
  state=…)` 한 줄을 출력한다 — 블록: `discovery.md` §2-1 4번. **대화·기억 속 SHA 는 쓰지 않는다**(rebase merge 가 재작성).
- base URL / API origin 발견 (`--url`·`--api-url` 이 있으면 건너뛴다). 후보가 여럿이면 `AskUserQuestion` — **추측 금지**.
- **호스트 가드**: 대상이 로컬(`localhost` · `127.0.0.0/8` · `::1` · `0.0.0.0`)이 아니면 `--allow-remote-host` 없이 정지 (Step 6 은 앱
  데이터에 쓰기를 한다). `--start` 를 준 경우에만 레포 루트에서 기동하고 종료 시 정리한다.

## Step 3: Pre-verification assertion 1 — serving checkout

**변경된 코드를 서빙하는 모든 프로세스**의 repo root 마다 같은 헬퍼에 루트와 `--content-url <모듈 URL> --symbol <diff 심볼>`
을 넘긴다(기준 `mergeCommit.oid // headRefOid`, `references/verify-contract.md` 2번). `verified` → 진행, `[WARN] SHA 불일치,
내용 일치` → 리포트에 싣고 진행, `mismatch` → **정지**하고 헬퍼 출력(state · TARGET_SHA 와 출처 · 서빙 HEAD · 뒤처진 커밋 수)을
`report-template.md` 정지 블록으로 낸다; "기능이 앱에 없다"는 내용 부재를 확인했을 때만. dirty 워킹 트리는 경고. 컨테이너
백엔드는 `devx_pr_verify_live_backend_identity.sh` — 호출 규약·판정 (verified/mismatch/unverified) 의 유일한 사본은 `discovery.md` §2-4.

## Step 4: Decide what to verify (`references/targets.md`)

우선순위: 연결된 **이슈의 AC**(체크 무관) → PR `Verification Evidence`·`Test plan` 미체크 항목(최종 diff 와 대조) → 라우트 추론(진입점까지) →
`AskUserQuestion`. `- [x]` 를 통과로 취급하지 않는다. 이어서 **각 분기에 도달할 데이터 상태**(계정·레코드)를 API 로 찾고 **feature flag 게이트**가 열려 있는지
확인한다 — 닫혀 있으면 결함이 아니라 미검증이며 켤지 말지를 묻는다. 도달 불가 분기는 `unverified[]`.

## Step 5: Driver + session (pre-verification assertions 2·3)

`references/driver.md` 의 사다리(playwright MCP → python → node → degraded)를 **브라우저 바이너리까지** 확인해 고르고, 그 드라이버가 가능케 하는 검사군을
확정한다. 그다음 `references/recipe-cache.md` 로 로그인·오버레이 해제·로케일 전환 레시피를 캐시에서 읽거나 발견한다. 여기서 **단언 2·3** 이 걸린다 — 전환이 실제로 적용됐는가,
대상이 가려지지 않았는가. 실패면 **측정하지 않고 정지**한다.

## Step 6: Measure (`references/assertions.md`)

먼저 diff 로 **축을 고르고**(`--matrix full` 은 opt-in), 변경 유형이 정하는 근거 형태로 각 항목을 단언한다: 측정값 · 형제 비교 · 지시-어포던스 · 셀렉터 규율 · 응답 가로채기
· 선행 조건 합성 · hit-test. 합성한 엔드포인트는 전부 기록한다.

## Step 7: Findings → issues (`references/findings.md`)

후보 1건마다 **자기 반증 3가설**(하네스 오류 · 데이터 상태 · 의도된 동작)을 먼저 세워 반증하고, 그다음 게이트 5개를 건다. 통과한 것만 발견 1건 = 이슈 1건으로
`Skill(gh-issue:issue-create, "--assignee @me")` 에 넘기되 생성 직전 **대상 레포를 출력**한다. 회귀와 기존 결함을 갈라 적고, PR 의 근거가 반증됐으면
그 정정도 수정안에 포함한다. `issue_mode` 가 `dry-run` 이면 본문만 출력, `none` 이면 초안조차 쓰지 않는다.

## Step 8-9: Report, then post it (`references/report-template.md` · `references/pr-comment.md`)

Step 8 은 그 양식으로 한 블록을 출력한다 — `Checks:` 만 적지 않는다. `Matrix:` `Unverified:` `Synthetic:` `Rejected:` `Created:` 가 빠지면
실제보다 강해 보인다. Step 9 는 Step 8 이 `[OK]`/`[WARN]` 이고 `post_comment=1` 일 때만 그 블록을 **그대로** 대상 PR 코멘트로 남긴다; 게시 경로·게시 여부
표·soft-fail 계약은 `references/pr-comment.md` 가 SSOT다.

## Constraints (전체 목록과 근거: `references/constraints.md`)

- 소스는 읽기 전용이되 앱 **데이터에는 쓴다**(dev/fake 스택 전용, 사용자가 띄운 서버는 죽이지 않고 `--start` 로 띄운 것만 정리한다).
- 자기 반증을 통과하지 못한 후보는 이슈로 만들지 않는다.
- 못 찾은 값을 추측하지 않고, 축소한 커버리지를 숨기지 않고, 자격증명을 어디에도 남기지 않는다.

## Related Skills

자매 스킬 `gh-verify:merged`(live=서빙 체크아웃 신원, merged=신선한 클론 신원). 발견 등록은 `gh-issue:issue-create`,
머지 **전** 정적 게이트는 `gh-verify:review-all`. 전체 표: `references/help.md`. 설명 길이 근거: `references/description-rationale.md`.
