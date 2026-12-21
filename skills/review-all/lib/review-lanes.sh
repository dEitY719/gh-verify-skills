#!/usr/bin/env bash
# review-lanes.sh — default reviewer lanes per PC mode (skills#34). One list for
# gh-issue:issue-review-all and gh-verify:review-all.
#
#   bash review-lanes.sh                -> lanes for this PC, e.g. claude,opencode,hermes
#   bash review-lanes.sh --preset P     -> the same as <ai>:P pairs (gh-verify --lanes form)
#   bash review-lanes.sh --known        -> every lane name any mode lists (validation set)
#
# Executed, never sourced. The mode comes from ~/.dotfiles-setup-mode through the
# vendored _dotfiles_setup_mode (DOTFILES_SETUP_MODE env wins over the file). A
# missing or unreadable file, an unknown mode or a missing reader -> FALLBACK.
# A lane outside the mode's list is never started; --ai / --lanes still override.
#
# SSOT: plugins/gh-issue-skills/lib/review-lanes.sh in the skills monorepo. Every
# other copy is byte-identical (tests/review-lanes-sync.sh there); edit the SSOT,
# then re-copy. Self-check: lib/review-args.selfcheck.sh.
set -u

FALLBACK="claude,codex,opencode,agy,hermes"

lanes_for() {
    case "$1" in
    # codex and agy left out: those subscriptions are paused.
    external) echo "claude,opencode,hermes" ;;
    internal) echo "claude,claude-onprem,opencode,opencode-onprem,hermes,omp" ;;
    # TODO(skills#34): the public list is not decided yet; it keeps the fallback.
    public) echo "$FALLBACK" ;;
    *) echo "$FALLBACK" ;;
    esac
}

if [ "${1-}" = --known ]; then
    { lanes_for external; lanes_for internal; lanes_for public; } |
        tr , '\n' | awk 'NF && !seen[$0]++' | paste -sd, -
    exit 0
fi

mode=""
reader="$(cd -P -- "$(dirname -- "$0")" && pwd)/vendor/shell-common/util/setup_mode_read.sh"
if [ -r "$reader" ]; then
    # shellcheck disable=SC1090
    . "$reader" && mode=$(_dotfiles_setup_mode 2>/dev/null) || mode=""
fi
lanes=$(lanes_for "$mode")

case "${1-}" in
"") echo "$lanes" ;;
--preset)
    case "${2-}" in '' | *[!A-Za-z0-9_-]*) echo "--preset needs one [A-Za-z0-9_-] token" >&2; exit 2 ;; esac
    printf '%s\n' "$lanes" | sed "s/,/:$2,/g; s/\$/:$2/"
    ;;
*) echo "Unknown argument: $1 (use --preset P or --known)" >&2; exit 2 ;;
esac
