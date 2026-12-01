#!/usr/bin/env bash
# Generate a commit message from staged changes and write it to lazygit's
# pending-commit file. Press `c` in lazygit afterwards to see it prefilled.
#
# Usage: ai-commit-msg.sh <repo|conventional>
# Env:   LAZYGIT_AI_COMMIT_CMD  harness command reading the prompt on stdin
#                               (default: "claude -p"; e.g. "codex exec", "gemini -p")
#        LAZYGIT_AI_DIFF_MAX    max diff bytes sent (default: 40000)
set -euo pipefail

mode="${1:-}"
case "$mode" in
repo | conventional) ;;
*)
	echo "usage: ${0##*/} <repo|conventional>" >&2
	exit 2
	;;
esac

cmd="${LAZYGIT_AI_COMMIT_CMD:-claude -p}"
max="${LAZYGIT_AI_DIFF_MAX:-40000}"

if git diff --cached --quiet; then
	echo "error: nothing staged" >&2
	exit 1
fi

git_dir=$(git rev-parse --git-dir)
out_file="$git_dir/LAZYGIT_PENDING_COMMIT"

stat=$(git diff --cached --stat)
diff=$(git diff --cached | head -c "$max")
if [ "$(git diff --cached | wc -c)" -gt "$max" ]; then
	diff+=$'\n[diff truncated]'
fi

if [ "$mode" = repo ]; then
	style="Match the style (tone, casing, prefixes, tense) of these recent commit subjects:
$(git log -n 10 --pretty=format:'%s' 2>/dev/null || true)"
else
	style="Use Conventional Commits for the first line: type(scope): summary. Types: feat, fix, docs, style, refactor, perf, test, build, ci, chore. Scope is optional."
fi

prompt="Write a git commit message for the staged changes below.

$style

Output rules:
- Output ONLY the commit message. No preamble, no explanation, no markdown fences, no trailers (no Co-Authored-By).
- First line: summary, at most 72 characters.
- Then a blank line.
- Then a concise description body (short bullets are fine) explaining what and why.

Diff stat:
$stat

Diff:
$diff"

raw=$(printf '%s\n' "$prompt" | bash -c "$cmd") || {
	echo "error: harness command failed: $cmd" >&2
	exit 1
}

# Strip ``` fence lines, Co-Authored-By trailers and leading/trailing blank lines.
msg=$(printf '%s\n' "$raw" | sed -e '/^[[:space:]]*```/d' -e '/^[[:space:]]*[Cc]o-[Aa]uthored-[Bb]y:/d' |
	awk 'NF{p=1} p{print}' |
	awk '{l[NR]=$0} END{n=NR; while(n>0 && l[n] ~ /^[[:space:]]*$/) n--; for(i=1;i<=n;i++) print l[i]}')

if [ -z "$msg" ]; then
	echo "error: harness returned empty output" >&2
	exit 1
fi

# lazygit format: summary, "\n", description (it trims the description).
summary=$(printf '%s\n' "$msg" | head -n 1)
body=$(printf '%s\n' "$msg" | tail -n +2 | awk 'NF{p=1} p{print}')
if [ -n "$body" ]; then
	printf '%s\n%s\n' "$summary" "$body" >"$out_file"
else
	printf '%s\n' "$summary" >"$out_file"
fi

echo "Wrote $out_file. Press c in lazygit to review and commit."
