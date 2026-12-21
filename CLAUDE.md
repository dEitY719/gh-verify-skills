# gh-verify-skills — Contributor Guidelines

This file is the AI context document for this repo. `AGENTS.md` is a symlink to
it, so Claude Code, Codex, Gemini CLI, and every other harness read the same
text. Edit `CLAUDE.md`; never replace the symlink with a second copy.

## What this repo is

A single-plugin skill marketplace. The plugin is named `gh-verify` and it
bundles the five skills that stand between a pull request and a trusted merge:

| Skill | Role |
|-------|------|
| `review-all` | Fans every available reviewer out over one PR in parallel, aggregates the verdicts into a merge-gate label, then runs the reply pass. |
| `live` | Proves the already-running app is serving the target commit, then drives the PR's claims through the browser. |
| `merged` | The same job for repos with nothing to serve: re-runs the checks inside a fresh clone of the merge commit. |
| `exception-merge-checklist` | A ten-point read-only audit run immediately before an exception-track hand-merge. |
| `post-merge-verify` | Dispatch only: closes the implementation tab, rebases main, opens the session that runs `live` or `merged`. |

The skills were extracted from `dEitY719/dotfiles`
(`claude/skills/{devx-pr-review-all,devx-pr-verify-live,devx-pr-verify-merged,devx-exception-merge-checklist,gh-pr-post-merge-verify}`)
as a snapshot — see the first commit for the source SHA. The dotfiles copies
remain in place for now; they are removed in a later phase of that repo's
migration plan (dEitY719/dotfiles#1410 Phase 4).

## Layout: root manifests, one flat `skills/`

This repo deliberately does **not** use the nested `plugins/<name>/skills/`
"mono" layout. Every harness manifest sits at the repo root and points at a
single flat `./skills/` directory:

```
.claude-plugin/{marketplace,plugin}.json   Claude Code
.codex-plugin/plugin.json                  Codex
.kimi-plugin/plugin.json                   Kimi CLI
.hermes-plugin/{plugin.yaml,__init__.py}   Hermes Agent
.opencode/plugins/gh-verify.js             OpenCode
.agents/plugins/marketplace.json           Antigravity
gemini-extension.json + GEMINI.md          Gemini CLI
skills/<name>/SKILL.md                     the skills themselves
```

Only Claude Code understands the nested mono layout. The other five harnesses
resolve manifests at the repo root and a skills tree at `./skills/`, so nesting
would silently cut this plugin down to Claude-Code-only. **Do not move the
manifests under a `plugins/` directory.**

## Shared assets live in `harness-skills` — link, never copy

Two things this repo depends on are owned by `dEitY719/harness-skills`
(dotfiles #1410 F-5 / D-10):

1. **Per-harness tool mappings** — `references/{codex,kimi,gemini,antigravity,hermes,opencode}-tools.md`.
   This repo carries no `references/` tree of its own; `GEMINI.md`,
   `.opencode/INSTALL.md`, and `.kimi-plugin/plugin.json` link there instead.
   If you are about to paste one in, stop and add a link — one tool rename must
   stay one edit, not fifteen (NF-2).
2. **The CI workflow** -- owned by the monorepo `dEitY719/skills`
   (`.github/workflows/skill-check.yml`, settings in `.github/plugins/gh-verify-skills.json`). Do not
   add checks inside this plugin directory.

## Rules for changing skills

- **Skill directory name is the identity.** `skills/<name>/` must match the
  `name:` field in that skill's `SKILL.md` frontmatter, and that field is the
  **bare** name (`review-all`), never namespaced (`gh-verify:review-all`). The
  harness supplies the `gh-verify:` prefix at invocation time.
- **Invocation form in prose is namespaced.** Body text referring to a skill as
  a command writes `/gh-verify:review-all`.
- **The pre-rename trigger phrases stay in the descriptions.** Every
  description still lists its dotfiles-era forms (`/devx:pr-verify-live`,
  `/gh-pr-post-merge-verify`, ...) alongside the new one, because muscle memory
  outlives a migration. Removing them is a regression, not a cleanup.
- **Progressive disclosure, on both axes.** `SKILL.md` stays under 100 lines
  **and** under 120 characters per line, and names which `references/` file to
  read and when. Detail lives in that skill's own `references/`. Do not inline
  a reference file back into `SKILL.md`. CI enforces the line count with
  `skill-check`'s shared default — `validate.yml` passes no `max-skill-lines`
  override, so there is nothing to raise — and the line width with this repo's
  own `tests/run.sh`, which the shared workflow runs for us. The width half
  exists because the count alone was gameable: `review-all/SKILL.md` sat at 99
  lines carrying 421-character ones (#34). Packing a paragraph horizontally
  satisfies the count and defeats what it stands for.
- **Description budget.** CI sums every skill description and fails past 5,440
  characters — Codex's context budget. Keep new descriptions tight.
- **`review-all`'s parallel fan-out is behaviour, not formatting.** Step 3
  runs every **reviewer** lane `--lanes` resolves to — by default this PC
  mode's list from `skills/review-all/lib/review-lanes.sh` (skills#34; the
  fallback is the five `claude`, `codex`, `opencode`, `agy`, `hermes`,
  each `:default`, dEitY719/gh-verify-skills#56, #77) — **at once**, through
  one `devx_pr_review_all_fanout` shell call that backgrounds every lane and
  waits for all of them (harness-agnostic since #77 D-8; it replaced one Agent
  per lane), and Step 3.5 aggregates their verdicts only after every lane has
  returned. A lane that errors is `skip` and feeds no verdict (#77 D-5). The parallelism is
  load-bearing (dEitY719/dotfiles#1613, dEitY719/dotfiles#1636, PR
  dEitY719/dotfiles#1598); a rewrite that serialises those lanes changes what
  the merge gate certifies. Two presets of one AI are two independent lanes,
  not one lane racing itself: that is what the `[:<preset>]` marker field and
  the preset-aware dedup guard exist to keep true.
- **The Step 2.5 self-fix writers are not among them, and must never run
  beside them** (dEitY719/gh-verify-skills#18, #77). The self-review fix —
  for claude, `/code-review high --fix` in a `claude -p` child, never a
  `Skill()` call or a fan-out lane (`skills/review-all/references/constraints.md`) — and then
  `/simplify` write to the working tree, so they run one at a time in Step 2.5
  — before the fan-out, on a tree asserted clean, edit-only, with the
  orchestrator committing after each returns and pushing once.
  Four same-day incidents came from running `/simplify` concurrently, the worst a
  subagent that read the orchestrator's edits as an attack and reverted a
  codex BLOCKER fix. Moving it back into Step 3's turn reopens all four:
  `skills/review-all/references/simplify-lane.md`.
- **Honour each skill's safety contract.** `live` and `merged` are read-only on
  source: findings leave as new issues via `gh-issue:issue-create`, never as edits.
  `exception-merge-checklist` mutates only as far as `git add` under
  `--auto-fix` and never commits. `post-merge-verify` never writes to GitHub.
  `review-all` never approves.
- **Never report a pass you did not measure.** Both verifiers stop before
  measuring when a pre-verification assertion fails, and both surface what they
  could not reach. A step that lets a skill fabricate coverage instead of
  failing is a bug, not a convenience.

## References to skills that live elsewhere

These five skills name skills that are **not** in this repo — `gh-pr:reply`,
`gh-pr:merge`, `gh-pr:merge-train`, `gh-issue:issue-create`, `gh-flow:issue`,
`gh-pr:review`, `gh-setup:label-bootstrap`, `/simplify`, `/code-review`. All
sixteen sibling repos exist, so **write each one in its own repo's namespace**
— the spelling above, taken from that repo's `.claude-plugin/plugin.json`
`name` plus its `skills/<dir>/`. There is no grace path: the siblings kept no
dotfiles-era aliases of their own, so a stale `gh:`/`devx:` name resolves to
nothing and simply fails. The exception is this repo's own pre-rename trigger
phrases inside a `description:` — see "Rules for changing skills" above.

Paths under `claude/skills/`, `shell-common/{lib,functions}/`, and
`tests/bats/<subdir>/` — those point into `dEitY719/dotfiles` and are labelled as such.
Only paths **inside** this repo were rewritten by the migration. This repo's own
bats suite is the flat `tests/bats/*.bats` (see "Tests").

## Tests

- `tests/run.sh` — the self-checks the shared `validate` workflow runs.
- `tests/bats/` — bats suites moved here from dotfiles (dEitY719/dotfiles#2200),
  run by `.github/workflows/bats.yml`. Locally:
  `BATS_LIB_PATH=<dir with bats-support,bats-assert> bats -r tests/bats`.
  Fixtures in `tests/bats/fixtures/` run the shipped code (fence-extracted or
  vendored), never a hand copy of it.

## Emojis

Not in prose, manifests, or workflow files — token efficiency, same rule as the
upstream dotfiles repo. **One exception:**
`skills/exception-merge-checklist/references/metrics-footer.md` contains the
emoji glyphs of the dotfiles ai-metrics PR footer. That footer is the single
SSOT-approved emoji exception upstream (#317 F-2, PR #320, #367), and a
reference file that specifies the footer's exact output has to show the real
glyphs. `lib/vendor/shell-common/functions/gh_pr_review.sh` is exempt for the
same reason one level down: it *prints* that footer, so its verbatim upstream
copy carries the glyphs too, and that tree is replaced wholesale by
`dEitY719/harness-skills`' `scripts/sync-shell-common-vendor.sh` — which lives
there, not in this repo — rather than edited here. `.shellcheckrc` exists for the same
reason: upstream is shellcheck-clean because the dotfiles repo root carries
one, and a vendored copy inherits the code but not the config. CI's emoji gate is passed both
prefixes in `allow-emoji-paths` for exactly those reasons. Do not widen the
allowlist further; do not add emoji anywhere else.

The one hand edit that tree does take is a `# SSOT:` / `# Bridges:` banner
repoint when upstream moves a function: the sync script only refreshes banners
files already carry and never writes one, so what this repo vendors and from
where is this repo's own declaration to keep true (#58). Executable content
below the banner still comes from the sync script, never from here.

## Version bumps

The version appears in seven manifests: `.claude-plugin/marketplace.json`,
`.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`,
`.kimi-plugin/plugin.json`, `.hermes-plugin/plugin.yaml`,
`gemini-extension.json`, and `package.json`. CI checks that they agree — bump
all of them together. Versioning is independent per repo (dEitY719/dotfiles#1410 D-9); this repo
does not move in lockstep with its siblings.
