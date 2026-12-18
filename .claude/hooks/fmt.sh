#!/usr/bin/env bash
# Claude Code PostToolUse hook for Edit|Write.
# Formats the edited file and applies safe lint fixes. If problems remain, they go to stderr
# with exit code 2 so Claude sees them. Silent and exit 0 when everything is clean.
INPUT=$(cat)

FILE=""
if command -v jq >/dev/null 2>&1; then
  FILE=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
elif command -v python3 >/dev/null 2>&1; then
  FILE=$(printf '%s' "$INPUT" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("tool_input",{}).get("file_path",""))' 2>/dev/null)
fi

[ -n "$FILE" ] && [ -f "$FILE" ] || exit 0

ROOT="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
[ -x "$ROOT/scripts/fix.sh" ] || exit 0

if ! OUT=$("$ROOT/scripts/fix.sh" "$FILE" 2>&1); then
  printf '%s\n' "$OUT" | tail -n 25 >&2
  exit 2
fi
exit 0
