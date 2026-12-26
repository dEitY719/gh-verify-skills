# Step 2.4 / 2.5 — bind SELF, then the self-fix pass (dEitY719/gh-verify-skills#77)

The harness running this skill reviews the PR itself and fixes what it finds,
**before** the Step 3 fan-out, so every reviewer lane reads the fixed head.
It is a writer step, so it inherits the #18 serialisation contract whole: a
clean tree, one writer at a time, edit-only writers, the orchestrator commits,
one push, push failure is the only hard-fail (`simplify-lane.md`).

## Step 2.4 — bind SELF

The model declares which harness it is running in, exactly as
`gh-issue:issue-create` Step 3.5 binds `HARNESS`:

```
SELF=claude | claude-onprem | codex | opencode | opencode-onprem | agy | hermes | omp | unknown
```

`claude-onprem` is Claude Code started through the on-prem wrapper: same harness,
different backend, so it is its own `SELF`. No `claude-onprem` on PATH → `claude`. On a
PC that has it, if you cannot tell the two apart → `unknown`, never a guess.

Declare it from what you know about yourself. **Never** derive it from env
variables (`CLAUDECODE`, ...): their names change between harness versions
(`session-skills` `worktree-spawn/references/agent-detection.md`). Not sure →
`SELF=unknown`, which skips only the self-fix pass (`self:unknown:skip(unidentified
harness)`); `/simplify` is still `n/a` and the fan-out runs as normal (#77 F-1).

## Step 2.5 — the substeps, in order

| # | Substep | Writer | Commit message |
|---|---|---|---|
| a | clean-tree gate | — | — |
| b | `LANES_START_TS=$(date +%s)` (carry as a literal into Step 3.4) | — | — |
| c | self review + fix (per `SELF`, below) | `claude -p` / `claude-onprem -p` child, or the session itself | `fix(<scope>): apply self-review findings (<SELF>)` |
| d | `/simplify` — `SELF=claude` or `claude-onprem` only, else `SIMPLIFY=n/a` | one edit-only Agent | `refactor(<scope>): simplify per /simplify` |
| e | one push if any commit was made, then drop stale `review-passed` | — | — |

**a — the clean-tree gate.** `git status --porcelain` must be empty. Non-empty
→ `SELF_FIX='skip(dirty)'`, `SIMPLIFY=skip`, print `[SKIP] self-fix: working tree
dirty`, and go straight to Step 3 (record `LANES_START_TS` there instead). This
gate is what makes each later `git add -A` stage only the step's own work.

**c and d run one after the other, never together.** c's commit lands before d
starts, so d's own gate (`simplify-lane.md` substep 1) sees a clean tree again
and its commit holds only `/simplify`'s hunks. Each step gets its own commit so
a bad one reverts alone. `<scope>` is derived exactly as in `simplify-lane.md`
(top-level dirs of the staged paths, read with `git diff --cached --name-only`
after `git add -A` so a rename counts under its new path, joined with `+`).

**e — the push** is `simplify-lane.md`'s "The commit, the push, and the stale
label" block, run **once** after c and d. A failed push exits 1 before any
reviewer lane is dispatched (#77 AC-7); the commits stay local.

## c, SELF=claude or claude-onprem — `/code-review high --fix` as a child CLI

`Skill(code-review, ...)` is refused (`disable-model-invocation`, see
`constraints.md`), so the built-in runs in a **separate** `claude -p` process,
where a slash command in the prompt takes the user-input path. AC-1 spike
(#77 comment): `claude -p "/code-review high --fix main" --permission-mode
acceptEdits` ran the review, printed 4 findings, edited the tree for 3, did not
commit, rc 0, inside `timeout 580` — D-3 path 1 adopted.

The child must be the CLI that is running this session, or the self-fix runs on
another backend. `claude-onprem` names itself; for `claude` the shared resolver
`_ai_cli_claude_bin` picks `$DOTFILES_CLAUDE_CLI`, else `claude-aws` when it is on
PATH (a bare `claude -p` ends in `Not logged in` on the internal PC,
dEitY719/dotfiles#2575), else `claude`.

Run it in one Bash call with a 600000 ms tool timeout; substitute the literal `SELF`:

```sh
SELF=<claude|claude-onprem>
_claude_bin=claude-onprem
if [ "$SELF" = claude ]; then
    _SC="${DOTFILES_ROOT:-$HOME/dotfiles}/shell-common"; if [ ! -f "$_SC/lib/ai_cli_registry.sh" ]; then [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || { printf '[gh-verify:review-all] no shell-common under %s, and CLAUDE_PLUGIN_ROOT is unset. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' "$_SC" >&2; return 1 2>/dev/null || exit 1; }; _SC="$CLAUDE_PLUGIN_ROOT/lib/vendor/shell-common"; fi
    unset -f _ai_cli_claude_bin 2>/dev/null || :; unalias _ai_cli_claude_bin 2>/dev/null || :; export SHELL_COMMON="$_SC"; [ -f "$_SC/lib/ai_cli_registry.sh" ] && . "$_SC/lib/ai_cli_registry.sh"
    [ "$(command -v _ai_cli_claude_bin 2>/dev/null)" = _ai_cli_claude_bin ] || { unset SHELL_COMMON; printf '[gh-verify:review-all] %s did not load a usable shell-common. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' "$_SC" >&2; return 1 2>/dev/null || exit 1; }
    _claude_bin=$(_ai_cli_claude_bin)
fi
_base=$(GH_HOST="$TARGET_HOST" gh pr view "$pr" -R "$TARGET_REPO" --json baseRefName -q .baseRefName)
# Outside the worktree: in the spike, out.txt/err.txt in cwd were swept into `git add -A`.
# Kept after the run (not /tmp, not deleted) so the child's own /code-review output is
# the audit trail for `self:$SELF:*` — the report alone cannot prove the built-in ran.
_logdir="${XDG_STATE_HOME:-$HOME/.local/state}/gh-verify/review-all"
mkdir -p "$_logdir" || exit 1
_log="$_logdir/selffix.$(printf '%s' "$TARGET_REPO" | tr / _).pr$pr.$(date +%Y%m%dT%H%M%S)"
_out="$_log.out"; _err="$_log.err"
_rc=0
if ! command -v "$_claude_bin" >/dev/null 2>&1; then
    _rc=127; echo "$_claude_bin CLI not found" >"$_err"
elif _to=$(command -v timeout || command -v gtimeout); then    # gtimeout: Homebrew coreutils
    "$_to" 580 "$_claude_bin" -p "/code-review high --fix ${_base:-main}" --permission-mode acceptEdits \
        </dev/null >"$_out" 2>"$_err" || _rc=$?
else    # shortcut: stock macOS has neither, so this one child runs unbounded; reuse
        # _gh_pr_review_timeout's POSIX fallback (dotfiles#2074) if it ever hangs --
        # source gh_pr_review.sh with DOTFILES_FORCE_INIT=1, it returns early otherwise
    "$_claude_bin" -p "/code-review high --fix ${_base:-main}" --permission-mode acceptEdits \
        </dev/null >"$_out" 2>"$_err" || _rc=$?
fi
if [ -n "$(git status --porcelain)" ]; then
    git add -A || exit 1
    # Staged names, not porcelain $2: a rename row's $2 is the OLD path (#80).
    _scope=$(git diff --cached --name-only | cut -d/ -f1 | sort -u | paste -sd+ -)
    git commit -m "fix(${_scope:-review-all}): apply self-review findings ($SELF)" || exit 1
    SELF_FIX=fixed
else
    SELF_FIX=clean
fi
if [ "$_rc" -ne 0 ]; then
    [ "$_rc" -eq 124 ] && _why="timeout 580s" ||
        _why=$(sed -n '/[^[:space:]]/{s/[[:space:]][[:space:]]*/ /g;p;q;}' "$_err" | cut -c1-80)
    SELF_FIX="skip(${_why:-exit $_rc})"
fi
echo "SELF_FIX=$SELF_FIX"; echo "SELF_FIX_LOG=$_out"; tail -n 40 "$_out"
```

- **Abnormal exit or timeout** → `self:<SELF>:skip(<reason>)`. Edits it already
  made are **kept and committed** — the child was the only writer, so they have
  one known author (#77 Error Cases).
- **Runtime fallbacks (D-3).** If the child reports findings but edits nothing,
  apply them with one edit-only
  Agent under the `simplify-lane.md` scope contract (path 2). If the slash
  command itself is rejected, run the in-session path below as claude and
  report `self:<SELF>:fixed(fallback)` (path 3). Neither is the default.
- The child inherits the calling shell's `CLAUDE_CONFIG_DIR`, so it bills the
  same account; it is a separate process, so there is no recursion into this
  session.

## c, SELF ∈ {codex, opencode, opencode-onprem, agy, hermes, omp} — in-session review

No Agent, no child CLI: the running harness does the review itself (D-7).

1. Read `gh pr diff <pr> -R <TARGET_REPO>`.
2. Review it against `gh-pr:review`'s `references/review-presets.md`: the
   common prefix plus the `thorough` preset body (the runtime copy is
   `_gh_pr_review_common_prefix` in `shell-common/functions/gh_pr_review.sh`).
3. Fix only the findings you judge valid, **edit-only** — the scope contract
   blockquote in `simplify-lane.md` applies to you verbatim.
4. The orchestrator then runs the commit half of the block above with
   `(<SELF>)` in the message. Edits → `SELF_FIX=fixed`; none → `SELF_FIX=clean`.

`/simplify` is a Claude Code built-in, so d is `SIMPLIFY=n/a` here (D-9).

## Outcomes

| `$SELF_FIX` | Meaning |
|---|---|
| `fixed` | findings fixed, commit made (pushed in e) |
| `fixed(fallback)` | `SELF=claude` or `claude-onprem` took D-3 path 3 |
| `clean` | review ran, nothing to change |
| `skip(<reason>)` | dirty tree, unidentified harness, missing CLI, timeout, non-zero exit |

Step 6 prints it as `self:<SELF>:<value>`. A self-fix skip is soft: the fan-out
still runs and it never downgrades the report to `[WARN]` on its own.
