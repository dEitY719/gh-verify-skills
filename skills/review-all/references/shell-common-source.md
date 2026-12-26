# review-all — sourcing shell-common (the two loader blocks)

Both blocks below are one-liners on purpose: every skill `Bash` call is a fresh
`bash --noprofile --norc`, so **nothing sourced in an earlier call carries over**.
Paste the block into the same call that uses the function it loads.

Each one resolves `shell-common` in two tiers — the dotfiles checkout first
(`$DOTFILES_ROOT`, default `$HOME/dotfiles`), then the plugin's own vendored copy
under `$CLAUDE_PLUGIN_ROOT/lib/vendor/shell-common` — and fails loudly with the
install hint if neither yields a usable function. `unset -f` first so a stale
definition from an outer shell cannot win.

## Step 1 — `devx_pr_review_all_parse`

```sh
_SC="${DOTFILES_ROOT:-$HOME/dotfiles}/shell-common"; if [ ! -f "$_SC/lib/devx_pr_review_all.sh" ]; then [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || { printf '[gh-verify:review-all] no shell-common under %s, and CLAUDE_PLUGIN_ROOT is unset. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' "$_SC" >&2; return 1 2>/dev/null || exit 1; }; _SC="$CLAUDE_PLUGIN_ROOT/lib/vendor/shell-common"; fi; unset -f devx_pr_review_all_parse 2>/dev/null || :; unalias devx_pr_review_all_parse 2>/dev/null || :; export SHELL_COMMON="$_SC"; [ -f "$_SC/lib/devx_pr_review_all.sh" ] && . "$_SC/lib/devx_pr_review_all.sh"; [ "$(command -v devx_pr_review_all_parse 2>/dev/null)" = devx_pr_review_all_parse ] || { unset SHELL_COMMON; printf '[gh-verify:review-all] %s did not load a usable shell-common. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' "$_SC" >&2; return 1 2>/dev/null || exit 1; }
```

Then, in the same call, normalize a PR URL in the `<pr>` slot and call the parser
(dEitY719/gh-verify-skills#96):

```sh
_GVR="${GH_VERIFY_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"; if [ -n "$_GVR" ]; then _NPA="$_GVR/skills/review-all/lib/normalize-pr-arg.sh"; [ -r "$_NPA" ] || { printf '[gh-verify:review-all] %s is not readable. On Claude Code this is a broken install.\n' "$_NPA" >&2; return 1 2>/dev/null || exit 1; }; _na=$(bash "$_NPA" "$@") || { return 2 2>/dev/null || exit 2; }; eval "set -- $_na"; _hl=0; for _a in "$@"; do case "$_a" in --lanes | --lanes=*) _hl=1 ;; esac; done; [ "$_hl" = 1 ] || { _ml=$(bash "$_GVR/skills/review-all/lib/review-lanes.sh" --preset default) && set -- "$@" --lanes "$_ml"; }; fi; devx_pr_review_all_parse "$@"
```

`lib/normalize-pr-arg.sh` turns `https://<host>/<owner>/<repo>/pull/<N>` (plus any
`/files`, `/commits`, trailing `/`, `?query`, `#fragment`) into `<N>`, and when no
`<remote>` was given inserts the git remote whose URL names the same host and
owner/repo. No matching remote, or an explicit `<remote>` naming another repo, exits 2
with the reason on stderr. Numbers and flags pass through unchanged, in order. Its
output is `printf %q`-quoted, which is what makes the `eval` safe. It runs from the
repository under review, which is the cwd Step 1 already assumes. The parser itself is
vendored from dotfiles and is not edited here; the normalizing stays in this skill.
The plugin root is `GH_VERIFY_ROOT`, else `CLAUDE_PLUGIN_ROOT` (the same tiers as
`exception-merge-checklist`). With both unset (a dotfiles-only harness) the step is
skipped and a URL gets the parser's own `PR# must be a positive integer` exit 2, exactly
as before; export `GH_VERIFY_ROOT=<plugin dir>` to enable it. Never resolve the script
from `$PWD`, which is the repository under review. When several remotes name the URL's
repo, the first in `git remote` order (alphabetical) wins. Matching is textual, so an
ssh host alias (`git@gh-work:org/repo`) or `url.insteadOf` remote does not match; pass the
number instead (`<N> <remote>`). `normalize-pr-arg.selfcheck.sh` runs this block for real.

With no `--lanes` in the arguments, the same block appends `--lanes` with this PC's
default list (skills#34): `lib/review-lanes.sh --preset default` reads
`~/.dotfiles-setup-mode` and prints `external` = claude, opencode, hermes; `internal` =
claude, claude-onprem, opencode, opencode-onprem, hermes, omp; anything else (`public`,
no file, unreadable, unknown) = the old five. A lane outside the list is never started;
an explicit `--lanes` wins. The list is shared with `gh-issue:issue-review-all`
(the copy is byte-identical to the SSOT, `gh-issue-skills/lib/review-lanes.sh`). With
no plugin root the step is skipped and the parser's own mode-blind default applies:
every registered name except `omp`.

## Step 3 — the lane list is chosen in Step 1

Step 3 used to load `_dotfiles_setup_mode` here to gate the `opencode` and
`hermes` lanes to the internal PC. dEitY719/gh-verify-skills#77 D-6 and
dEitY719/dotfiles#2069 removed that gate. skills#34 brought the mode back one step
earlier, as the default `--lanes` Step 1 appends: every lane in that list is
tried, and one whose CLI or model env is missing comes back `skip`. Step 3 loads
`devx_pr_review_all.sh` with the same tiered loader as Step 1
(`duplicate-review-guard.md` carries the block) and calls
`devx_pr_review_all_fanout`, which sources `gh_pr_review.sh` from the
`SHELL_COMMON` that loader exported — the vendored copy when there is no
dotfiles checkout.
