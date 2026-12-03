---
name: exception-merge-checklist
# Description is 287 chars, over check 16's 250-char band, on purpose — the two
# dotfiles-era aliases are protected by CLAUDE.md "Rules for changing skills".
description: >-
  Run a 10-point read-only sanity check on a PR right before an exception-track
  hand-merge — regressions ordinary CI gates miss. Use for
  /gh-verify:exception-merge-checklist, /devx:exception-merge-checklist,
  /devx-exception-merge-checklist,
  "예외 트랙 머지 전 점검", "exception PR pre-merge audit".
disable-model-invocation: true
license: MIT
allowed-tools: Bash, Read, Grep, Glob, Edit
metadata:
  model_recommendation:
    tier: haiku
    reason: "checklist generation with low reasoning; 10 read-only checks aggregated"
    claude: prefer
    non_claude: advisory-only
---

# gh-verify:exception-merge-checklist — Pre-merge 10-point sanity check

## Role

"예외 트랙"(CI 는 초록이지만 추가 검토와 함께 손으로 머지하는 PR) 머지 **직전**에 도는 **읽기 전용 10항목 점검**. C1–C5 는 PR 메타데이터/CI 상태를 검증하는 게이트(일부 결과는
WARN 이며 머지를 막지 않는다), C6–C10 은 PR #727 회귀를 잡는 감지기다(Step 2) — 카탈로그와 인자/플래그 표는 `references/help.md`. 기본은 읽기 전용이며
`--auto-fix` 도 C8 / C9 만 스테이징한다(커밋하지 않는다).

## Help

If arg #1 is `-h`, `--help`, or `help`, read `references/help.md` and output its content verbatim, then stop. No API
calls.

## Step 1: Parse Args + Resolve PR

Record `START_TS=$(date +%s)` immediately for elapsed-time tracking in Step 5.

Positional: `[<PR#>]`. Optional flags: `--skip-bisect`, `--auto-fix`, `--build-cmd <cmd>`. Full table in
`references/help.md`.

- `<PR#>` omitted → auto-detect via `gh pr view --json number,headRefName,baseRefName,url` on the current branch. No
  PR for the branch → exit 3.
- Resolve `TARGET_REPO=<owner>/<repo>` via `git remote get-url origin` (parse `https://github.com/<o>/<r>.git` or
  `git@github.com:<o>/<r>.git`). Missing remote → `git remote -v` and stop with exit 2.
- Bad / unknown flag → usage pointer and stop with exit 2.

## Step 2: Run 10 Checks

Paste the call block from `references/run-checks.sh.md`. It runs `lib/run-checks.sh`, which owns the ten checks and
the rules that used to be instructions here: the run order (C1–C5 and C7–C10 in parallel, C6 serial because it walks
every commit), no fail-fast, and `N/A`-with-a-reason rather than `FAIL` when a check's tooling is absent. Twelve
tab-separated rows come back — ten `C<n>` verdicts of `PASS` / `WARN` / `FAIL` / `N/A`, then `SCORE` and `VERDICT`.

Exit 2 with a `[FATAL]` line and no rows means the helper itself could not run — a missing argument, no `gh`, no git
worktree. That is not a check verdict: propagate it as the skill's exit 2 rather than reporting ten failures.

`references/checks.md` is what each row *means*: pass condition, recovery hint, and the PR #727 regression behind it.
C6 is fully opt-out via `--skip-bisect`; C7–C10 are **not** opt-outable — they are the core regression detectors.

## Step 3: Render Report

Read `references/report-template.md` for the exact format, and render Step 2's rows into it — do not re-count them.
The report has the PR header, two tables (Gating C1–C5 + Regression C6–C10), the `SCORE` row's Score line, the
`VERDICT` row's Verdict line, and a Recovery Actions section with one bullet per WARN / FAIL (PASS / N/A produce no
bullet), each taken from that check's recovery hint in `references/checks.md`. Do NOT prepend filler prose.

## Step 4: Optional Auto-fix (`--auto-fix` only)

Only when `--auto-fix` is set AND the report shows at least one deterministic FAIL among C8 (`.openapi-lock`
regenerate via `bash scripts/update-openapi-lock.sh`, then re-verify `sha256sum -c`) or C9 (`bunx prettier --write` on
the exact files reported, scoped to `*.md` / `*.json` / `*.yml` / `*.yaml` only). All other FAILs require human
judgment and are never auto-fixed.

After fixes, `git add` the touched files only and stop. **Never run `git commit`** — the user invokes `/gh-pr:commit`
separately so the commit message is human-authored. Print the staged file list and a hint pointing to `/gh-pr:commit`.

## Step 5: AI Metrics Footer

Read `references/metrics-footer.md` for the comment format and soft-fail policy. The footer is posted as a PR comment
(not a body edit) so it never conflicts with the per-step metric blocks written by other skills.
`GH_DISABLE_AI_METRICS=1` skips this step entirely (issue #399 contract).

## Constraints

- **Read-only default.** Never merge, approve, push, or edit PR body/labels. Only `--auto-fix` mutates, and only as
  far as `git add` (never `git commit`).
- **No fail-fast; `--skip-bisect` is C6's only opt-out.** Both bind in Step 2, stated there.
- **Exit codes**: `0` (all PASS or only WARN) / `1` (≥ 1 FAIL) / `2` (bad args, missing remote, or Step 2's helper
  could not run) / `3` (no PR detected). `0` vs `1` is Step 2's `VERDICT` row, not a recount.
- **Never silently switch the build command.** If `--build-cmd` is absent and `bun run build` does not exist, mark C6
  `N/A` with the reason — do NOT guess `npm test`.

## Related Skills

`gh-pr:approve` (normal review/approve flow) · `gh-pr:merge` (merge an approved PR) · `gh-resolve:conflict` (conflicts
before merging) · `gh-pr:merge-emergency` (incident bypass with audit) · `gh-pr:commit` (commit what `--auto-fix`
staged).
