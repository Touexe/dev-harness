#!/usr/bin/env bash
# Format and apply SAFE lint fixes to the given files. Prints only what is left over.
# usage: scripts/fix.sh <file>...
# exit 0 = clean (or nothing to do), exit 1 = problems remain that need a human or the strong model.
#
# Used by: the Claude Code PostToolUse hook, scripts/oc.sh (after each OpenCode run),
# and anything else that wants the same behavior.
# Biome: `check --write` applies safe fixes only. Unsafe fixes are never applied here.
set -uo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT" || exit 0

STATUS=0
JS=()
GO=()
for f in "$@"; do
  [ -f "$f" ] || continue
  case "$f" in
    *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.json|*.jsonc|*.css) JS+=("$f") ;;
    *.go) GO+=("$f") ;;
  esac
done

if [ ${#JS[@]} -gt 0 ]; then
  BIOME=()
  if [ -x "$ROOT/node_modules/.bin/biome" ]; then
    BIOME=("$ROOT/node_modules/.bin/biome")
  elif command -v biome >/dev/null 2>&1; then
    BIOME=(biome)
  else
    echo "fix.sh: biome not found, skipped ${#JS[@]} JS/TS file(s)" >&2
  fi
  if [ ${#BIOME[@]} -gt 0 ]; then
    "${BIOME[@]}" check --write --no-errors-on-unmatched "${JS[@]}" || STATUS=1
  fi
fi

if [ ${#GO[@]} -gt 0 ]; then
  if command -v goimports >/dev/null 2>&1; then
    goimports -w "${GO[@]}" || STATUS=1
  fi
  gofmt -w "${GO[@]}" || STATUS=1
fi

exit $STATUS
