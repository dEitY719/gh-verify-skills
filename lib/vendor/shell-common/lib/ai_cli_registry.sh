#!/bin/sh
# VENDORED — do not edit here.
# SSOT: dEitY719/dotfiles shell-common/lib/ai_cli_registry.sh
# Synced 2026-12-26T00:28Z by dEitY719/harness-skills scripts/sync-shell-common-vendor.sh — re-run that script to update.
# shellcheck shell=bash
# shell-common/lib/ai_cli_registry.sh
# The one list of AI CLI lane names (issue #2575). Every --ai validator, help
# text and error message reads it from here; tests/bats/functions/
# ai_cli_run.bats scans tracked *.sh for a second hard-coded copy.
#
# Pure function library: no interactive guard, no output at file scope —
# same rationale as lib/gh_host.sh. Sourced by lib/ai_cli_run.sh (so its
# vendored copies must ship this file next to it), functions/gh_pr_review.sh,
# lib/gh_pr_reply_targeted_review.sh and tools/integrations/claude.sh.

# _ai_cli_names [<sep>] — print the lane names joined by <sep> (default: one
# space), e.g. `_ai_cli_names ', '` for messages, `_ai_cli_names '|'` for usage.
_ai_cli_names() {
    _acn_out=""
    for _acn in codex agy claude claude-onprem opencode opencode-onprem hermes omp; do
        _acn_out="${_acn_out:+$_acn_out${1- }}$_acn"
    done
    printf '%s\n' "$_acn_out"
    unset _acn _acn_out
}

# _ai_cli_is_known <name> — 0 when <name> is exactly one registered lane.
_ai_cli_is_known() {
    case "${1-}" in
    "" | *[!a-z-]*) return 1 ;;
    esac
    case " $(_ai_cli_names ' ') " in
    *" $1 "*) return 0 ;;
    esac
    return 1
}

# _ai_cli_claude_bin — print the claude executable to run (issue #2575).
# Priority: $DOTFILES_CLAUDE_CLI (a command name or path, no extra args) >
# a `claude-aws` executable file on PATH (internal PC: `claude --settings
# <gateway profile>` wrapper; bare `claude -p` there ends in "Not logged in")
# > `claude`. A claude-aws shell function or alias does not count: callers run
# the name with `command` / `timeout`, which only find files (PR #2585 review).
# Shared by the claude review lane (_ai_cli_run / _ai_cli_require), claude_yolo
# and any skill that spawns a headless claude (review-all's self-fix child):
# call this instead of writing a second resolver.
_ai_cli_claude_bin() {
    if [ -n "${DOTFILES_CLAUDE_CLI-}" ]; then
        printf '%s\n' "$DOTFILES_CLAUDE_CLI"
    elif case "$(command -v claude-aws 2>/dev/null)" in /*) true ;; *) false ;; esac; then
        printf '%s\n' claude-aws
    else
        printf '%s\n' claude
    fi
}
