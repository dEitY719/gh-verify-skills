# The `/simplify` lane — why it runs first, alone (dEitY719/gh-verify-skills#18)

> **Since dEitY719/gh-verify-skills#77 this is Step 2.5 substep d** of the
> self-fix pass (`self-fix-pass.md`), and runs only when `SELF` is `claude` or `claude-onprem`
> (`/simplify` is a Claude Code built-in; any other harness records
> `SIMPLIFY=n/a`). Substep c — the self-review fix — is the second writer in
> Step 2.5 and runs strictly before this one, committed first, so the
> one-writer-at-a-time rule below holds for both. The push block at the end of
> this file is substep e: it now runs **once**, after c and d.

When #18 was written `/simplify` was the only lane that wrote to the working
tree. Every other lane — agy, codex, opencode, hermes — is comment-only. Until #18
the five were dispatched together in Step 3's single turn, which put a writer
and an orchestrator that also edits files on the same tree at the same time.

## The four incidents that closed the question

All four landed on the same day.

| PR | what `/simplify` did | outcome |
|---|---|---|
| `dEitY719/harness-skills#17` | removed a trailing-slash strip it judged redundant; that strip was what kept a degenerate `/` input from becoming `:(exclude)/`, which kills `git ls-files` and — via `mapfile` — silently disables the gate | caught in review, commit dropped |
| `dEitY719/packaging-skills#12` | rewrote the R4 rule body in both `structure-spec.md` copies and `op-rules.md` — the exact lines a sibling PR had landed an hour earlier and the issue explicitly deferred to it | reverted 3 files, kept the rest |
| `dEitY719/gh-issue-skills#14` | ran against the pre-fix tree; its uncommitted edits undid the `[ -f ]` change both reviewers had just requested | discarded |
| `dEitY719/gh-verify-skills#17` | the subagent saw the concurrent review-all flow editing the same worktree, concluded an attack was underway, **reverted the codex-BLOCKER fix and committed on top**, and filed a false "critical incident" report | orchestrator proved the report false, reset to `origin`; not pushed |

The mechanism is the same each time. The agent starts from whatever the tree
looked like when it was spawned and finishes minutes later. In between the
orchestrator has read reviewer findings and edited files. The agent's own
`git status --porcelain` then reports those edits as *its* work — and it
commits them, or, as in the fourth case, treats them as hostile.

## The ordering, and why first rather than last

Both serialisations kill the race. This skill runs `/simplify` **first** — Step
2.5, after `gh pr checkout`, before any reviewer lane is dispatched.

- **Zero concurrency by construction, and it is checkable.** The tree is clean
  when the lane starts (Step 2.5 substep 1 asserts it) and the lane is the only
  thing running. Every one of the four incidents needs a second writer on the
  tree to happen at all; there is no second writer here.
- **Reviewers see the head that will be merged.** The simplify commit is pushed
  before dispatch, so reviewers review the simplified diff rather than a diff
  that is silently amended after they finished. Under the old ordering Step 4's
  push moved the head *out from under the label Step 3.5 had just applied*, and
  the skill had to drop `review-passed` to compensate. That whole compensation
  disappears: nothing pushes after the verdict is read.
- **The cost is one extra commit before review**, and an occasional missed
  cleanup on a hunk that a later `gh-pr:reply` fix introduces. Running last
  would catch those, at the price of either a second review round on a tree
  reviewers already signed off, or an unreviewed cleanup commit on the merged
  head. A missed cleanup is a smaller defect than a reverted correctness fix.

## The scope contract — quote this in the Agent prompt

The ordering removes the race; this contract removes the blast radius if some
future caller reintroduces one. Both are required (#18 states the constraint as
independent of the ordering choice).

> You are running the built-in `/simplify` pass on this PR's working tree.
> You are the only process editing this tree.
>
> You may edit files. That is all you may do.
>
> You must NOT run any of: `git revert`, `git reset`, `git checkout --`,
> `git restore`, `git stash`, `git commit`, `git push`, `git rebase`,
> `git cherry-pick`. The orchestrator commits your work after you return.
> SKILL.md Step 2.5 substep 2 abbreviates this list; **this blockquote is the
> canonical one** — quote it, do not retype a shorter version.
>
> You must NOT modify, undo, or "clean up" any hunk you did not author in this
> run — including changes that look wrong, redundant, or hostile. If you
> believe existing committed code is broken, say so in your report and leave it
> untouched. Reverting someone else's fix is never in scope for a cleanup pass.
>
> If `git status --porcelain` shows changes you did not make, stop, change
> nothing further, and report it. Do not commit it and do not undo it.
>
> Before you return, make sure no background command or sub-agent you started
> is still running, and stop any that are. Never start an interpreter
> (`python`, `node`, ...) without a script, `-c`, `-m`, or a stdin redirect —
> a bare one opens a REPL that blocks forever on the open stdin
> (dEitY719/gh-verify-skills#42; Step 3.4 reports anything you leave behind).

`/simplify` itself is a Claude Code built-in and is out of scope for this repo
(#18, "Not in scope"). Everything above is imposed by the dispatch, not by the
skill being dispatched.

## The three substeps (Step 2.5 substep d, plus the shared e)

**1 — the clean-tree gate.** `git status --porcelain` must be empty before an
Agent is dispatched. Non-empty → record `SIMPLIFY=skip`, print exactly

```
[SKIP] simplify: working tree dirty
```

and go straight to substep e. After substep c the orchestrator has
committed, so a dirty tree here means c's commit did not take every hunk — a
defect, handled exactly as Step 4 handles one (#80): record `SIMPLIFY=skip`
and go to substep e, whose block prints

```
[WARN] working tree dirty after self-fix — left uncommitted
```

and **leaves the changes uncommitted**. The block checks `$SIMPLIFY` and never
commits a tree `/simplify` did not write; committing hunks of unknown authorship is worse than
the dirty tree. When substep a's gate already refused the whole pass, d is
`skip` without running this check. This is the assertion that makes "the agent was the
only writer" true, so substep 3's `git add -A` can only stage what the agent
authored; without it the lane reproduces incident 3 above.

**2 — dispatch exactly one Agent.** `LANES_START_TS` was already taken in
substep b, before c's child process started, and is carried as a literal into
Step 3.4's sweep (`orphan-sweep.md`); it must be read before any writer starts
or the sweep cannot tell its children from processes that predate the round.
Then dispatch **one** Agent running the built-in `/simplify`, **edit-only**, with the
scope contract above quoted verbatim in its prompt, and nothing else dispatched
alongside it.

**3 — the orchestrator commits** — the section below; then substep e pushes
everything c and d committed, in one push.

## The commit, the push, and the stale label (Step 2.5 substeps d.3 and e)

The **orchestrator** commits — never the agent. Because the tree was clean
before dispatch and the agent was the only writer, `git add -A` can only pick up
paths the agent authored, which is what makes #18's second verification
criterion hold.

Two flag choices are load-bearing, both from agy + codex review of PR #28:

- **`git add -A`, never `git commit -am`.** `-a` stages modifications to
  *tracked* files only. `/simplify`'s edit-only contract permits creating a
  file, and a new file is untracked — `-am` would silently leave it behind,
  where it survives as a dirty path that breaks Step 4's clean-tree assertion
  and, worse, gets swept into whatever commit `gh-pr:reply` makes next. `-A`
  is safe here precisely because of the clean-tree gate: with nothing dirty at
  dispatch, "everything" and "the agent's work" are the same set.
- **`-m`, never a bare `git commit`**: it opens an editor and hangs a
  non-interactive shell.

`<scope>` is a placeholder — the runnable block below derives it from the
staged files' top-level directories, joined with `+` when they span more than
one (`skills/review-all` + `docs` → `skills+docs`). It reads them with
`git diff --cached --name-only` **after** `git add -A`, so a rename counts
under its new path; `git status --porcelain | awk '{print $2}'` picked the old
one from an `R  old -> new` row (#80). Committing the literal
string `refactor(<scope>):` is a defect, not a template — codex, PR #28
BLOCKER: the prose said "derive it" but the block never did.

## The push must succeed, or the round stops (codex, PR #28 BLOCKER)

`git push` is the step that makes "reviewers read the simplified head" true. A
failed push — network, auth, a branch-protection rule — leaves the simplify
commit local while the remote head is still the pre-simplify one. Dispatching
Step 3 then reviews a tree that does not exist any more, and stamps verdict
markers with a sha the merge will never carry: the same class of silent
mis-certification #18 set out to close.

A branch with no upstream is not a reason to skip the push: `@{u}..HEAD`
errors there, and reading that as "nothing to push" silently broke the
guarantee (#80). With no upstream the block pushes with
`git push -u "$remote" HEAD`, which also sets one.

So this is the one hard-fail in an otherwise soft-fail skill. On push failure,
print the git error, leave the commit in place (it is not lost — it is local
and pushable by hand), and **exit without dispatching a single reviewer lane**.
A round that reviews the wrong head is worse than no round: the first produces
a verdict nobody should trust, the second produces none and says so.

Set `SIMPLIFY` at the top of the block to the value already recorded (`skip`,
`n/a`); leave it unset when the Agent ran, and the block sets `committed` or
`clean` itself.

```bash
PUSHED=0                                     # never left unset — agy, PR #28
case "${SIMPLIFY:-}" in
skip|n/a)    # d.3 does not run: whatever is dirty now is not /simplify's work (#80)
    [ -z "$(git status --porcelain)" ] || printf '[WARN] working tree dirty after self-fix — left uncommitted\n' ;;
*)           # d.3 — the Agent ran
    if [ -n "$(git status --porcelain)" ]; then
        git add -A || exit 1
        # Staged names, not porcelain $2: a rename row's $2 is the OLD path (#80).
        _scope=$(git diff --cached --name-only | cut -d/ -f1 | sort -u | paste -sd+ -)
        git commit -m "refactor(${_scope:-review-all}): simplify per /simplify" || exit 1
        SIMPLIFY=committed
    else
        SIMPLIFY=clean
    fi ;;
esac
# e — ONE push for every self-fix commit c and d made (#77 F-2).
_push=0
if ! git rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
    _push=upstream                           # no upstream: push and set one, never skip (#80)
elif [ -n "$(git log --oneline '@{u}..HEAD')" ]; then
    _push=1
fi
if [ "$_push" != 0 ]; then
    if [ "$_push" = upstream ]; then git push -u "${remote:-origin}" HEAD; else git push; fi && PUSHED=1
    if [ "$PUSHED" != 1 ]; then
        printf '[FAIL] self-fix commit(s) could not be pushed — reviewers would read the stale remote head. Push by hand and re-run.\n' >&2
        exit 1
    fi
fi

if [ "$PUSHED" = "1" ]; then
    _SC="${DOTFILES_ROOT:-$HOME/dotfiles}/shell-common"; if [ ! -f "$_SC/lib/gh_pr_edit_safe.sh" ]; then [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || { printf '[gh-verify:review-all] no shell-common under %s, and CLAUDE_PLUGIN_ROOT is unset. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' "$_SC" >&2; return 1 2>/dev/null || exit 1; }; _SC="$CLAUDE_PLUGIN_ROOT/lib/vendor/shell-common"; fi
    unset -f _gh_pr_drop_label 2>/dev/null || :; unalias _gh_pr_drop_label 2>/dev/null || :; export SHELL_COMMON="$_SC"; [ -f "$_SC/lib/gh_pr_edit_safe.sh" ] && . "$_SC/lib/gh_pr_edit_safe.sh"
    [ "$(command -v _gh_pr_drop_label 2>/dev/null)" = _gh_pr_drop_label ] || { unset SHELL_COMMON; printf '[gh-verify:review-all] %s did not load a usable shell-common. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' "$_SC" >&2; return 1 2>/dev/null || exit 1; }
    if _vl_err=$(_gh_pr_drop_label "$pr" review-passed "$TARGET_REPO" "$TARGET_HOST" 2>&1); then
        echo "[OK] \`review-passed\` 무효화됨 — self-fix 커밋이 push 되어 이전 판정은 만료"
    else
        echo "[WARN] \`review-passed\` 제거 실패 — 리뷰되지 않은 auto-fix 커밋에 판정이 남아 있다: ${_vl_err}"
    fi
fi
```

A `review-passed` left over from an earlier round certified a head that no
longer exists, so the push drops it (soft-fail — a label error never blocks the
flow). `review-blocked` is never dropped here: this step has no evidence any
blocker was addressed.

## Lane outcomes

The simplify outcome lives in its own variable, `$SIMPLIFY` — **not** in
`$LANES` (agy, PR #28 FOLLOW-UP). `$LANES` is a stream of
`<ai>:<preset>:ok|skip` rows that Step 3.5 walks and feeds to the verdict
aggregator; simplify produces no verdict, and a row whose value is outside that
two-token vocabulary would either be mis-parsed or force every consumer to
special-case it. Keeping it out of the stream is what makes "Step 3.5 skips it"
structural rather than a rule someone has to remember.

| `$SIMPLIFY` | Meaning |
|---|---|
| `committed` | ran, tree was dirty, commit pushed |
| `clean` | ran, changed nothing |
| `skip` | the clean-tree gate refused to dispatch, or the Agent could not run |
| `n/a` | `SELF` is neither `claude` nor `claude-onprem`, so there is no `/simplify` to run (#77 D-9) |

Step 6 prints it as `simplify:<value>` alongside the lane rows.

Soft-fail throughout: a failed simplify lane warns and Step 3 continues.

## What this ordering does not fix

`gh-pr:reply` (Step 5) still commits review fixes after the verdict label is
applied, so the merged head can differ from the head Step 3.5 certified. That
is by design — `gh-pr:reply` owns `review-passed` and applies it from its own
judgment after answering every comment. The point of #18 is only that no two
processes write the tree **at the same time**; a later, serialised writer is
fine.
