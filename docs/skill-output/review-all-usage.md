# review-all 사용 결과

> **한 줄 요약** — PR 번호를 받아 리뷰어 전 레인의 판정을 집계한 머지 게이트 라벨과 답변 패스를 생성합니다.

```
PR 번호  ──▶  /gh-verify:review-all  ──▶  레인별 리뷰 + 게이트 라벨 + 코멘트 답변
```

## 1. 실행한 명령

```
/gh-verify:review-all <PR#> [--no-reply] [--defer-reply <M>]
```

## 2. 입력

- 대상 후보 PR — `dEitY719/dotfiles#1670`
- self-fix 패스 — Step 2.5 에서 리뷰보다 먼저, 한 번에 하나씩. `SELF=claude`/`claude-onprem` 이면
  같은 CLI 의 `-p "/code-review high --fix <base>"` 자식 뒤에 `/simplify`, 다른 하네스는 in-session `thorough` 리뷰
  (`simplify:n/a`). 보고 줄에 `self:<SELF>:<결과>` 로 남는다
- 리뷰 레인 — claude, codex, opencode, agy, hermes (Step 3 에서 한 번의 셸 호출로 병렬, PC 모드별 기본 목록, 예시는 그 외 PC.
  에러 난 레인은 `<ai>:SKIP(<사유>)` 로 남고 판정에서 제외된다)

## 3. 결과

**실행하지 않았다 — 외부 발신 작업이라 무인 실행 대상이 아니다.** 막힌 사유는 도구 부재가
아니라 부작용이다. 실측한 상태는 다음과 같다.

| 항목 | 실측 |
|---|---|
| 리뷰어 CLI 설치 | agy / codex / opencode / hermes **4개 모두 설치됨** — 도구는 갖춰져 있다 |
| 대상 PR 상태 | 이미 **MERGED** (2026-09-01T07:46:06Z) |
| 대상 PR 라벨 | 이미 `review-passed` — 머지 게이트를 통과한 PR 이다 |

실행하면 이미 머지되어 게이트를 통과한 실제 PR 에 리뷰 코멘트와 라벨을 **새로 쓰고**,
외부 AI CLI 레인을 실제로 호출한다. 되돌리기 어렵고 바깥으로 나가는 쓰기 작업이므로
사용자 확인 없이 돌리지 않았다.

`--no-reply` 를 붙여도 답변 패스만 건너뛸 뿐 레인 팬아웃과 집계 코멘트 게시는 그대로
일어나므로 안전한 우회로가 아니다. 실행 기록이 필요하면 **머지 전** PR 을 대상으로
사용자 승인 아래 한 번 돌린 뒤 이 문서를 실측으로 교체하면 된다.
