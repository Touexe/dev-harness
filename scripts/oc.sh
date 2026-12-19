#!/usr/bin/env bash
# Dispatch one task to an OpenCode agent and print a short result.
# usage: [OC_TASK=<tasks.md id>] scripts/oc.sh <agent> "<task prompt>" [provider/model]
#
# Model resolution: arg 3 > per-agent env var > the agent's own configured model.
#   OC_DEV_MODEL     for senior-dev
#   OC_QA_MODEL      for senior-qa
#   OC_REVIEW_MODEL  for adversarial-reviewer
# Check flags on your version: opencode run --help
set -uo pipefail

AGENT="${1:?usage: oc.sh <agent> \"<task>\" [model]}"
TASK="${2:?missing task prompt}"
MODEL="${3:-}"

if [ -z "$MODEL" ]; then
  case "$AGENT" in
    senior-dev)           MODEL="${OC_DEV_MODEL:-}" ;;
    senior-qa)            MODEL="${OC_QA_MODEL:-}" ;;
    adversarial-reviewer) MODEL="${OC_REVIEW_MODEL:-}" ;;
  esac
fi

# Safety: require a clean tree so a bad run is one `git reset --hard` away.
if [ "${OC_ALLOW_DIRTY:-0}" != "1" ] && [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  echo "exit=3 refused: uncommitted changes. Commit first (or set OC_ALLOW_DIRTY=1)."
  exit 3
fi

ARGS=(run --agent "$AGENT")
[ -n "$MODEL" ] && ARGS+=(-m "$MODEL")

LOG=$(mktemp /tmp/oc-XXXXXX.log)
opencode "${ARGS[@]}" "$TASK" > "$LOG" 2>&1
CODE=$?

# Harness-side formatting and safe lint fixes (costs no model tokens).
# The tree was clean before the run, so every changed or new file is the agent's.
FIXLOG=$(mktemp /tmp/oc-fix-XXXXXX.log)
FIXSTATUS=0
CHANGED=$(git ls-files -m -o --exclude-standard 2>/dev/null)
if [ -n "$CHANGED" ] && [ -x "$(dirname "$0")/fix.sh" ]; then
  # shellcheck disable=SC2086
  echo "$CHANGED" | xargs -d '\n' "$(dirname "$0")/fix.sh" > "$FIXLOG" 2>&1 || FIXSTATUS=$?
fi

# Fact files the agent wrote or changed must be valid (see docs/facts.md). A missing file is caught by oc-dispatch,
# which knows the expected path.
FACTSTATUS=0
FACTLOG=$(mktemp /tmp/oc-facts-XXXXXX.log)
FACTFILES=$(printf '%s\n' "$CHANGED" | grep -E '/facts/[^/]+\.json$' || true)
if [ -n "$FACTFILES" ] && [ -x "$(dirname "$0")/facts.sh" ]; then
  echo "$FACTFILES" | xargs -d '\n' "$(dirname "$0")/facts.sh" validate > "$FACTLOG" 2>&1 || FACTSTATUS=$?
fi

# One line per dispatch for scripts/dispatch-stats.sh. Kept inside .git so it never dirties the tree
# (a dirty tree makes the next dispatch refuse). OC_TASK is the tasks.md id, e.g. 1.2.
GITDIR=$(git rev-parse --git-dir 2>/dev/null || true)
if [ -n "$GITDIR" ]; then
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "${OC_TASK:--}" "$AGENT" "${MODEL:-default}" \
    "$CODE" "$FIXSTATUS" "$FACTSTATUS" >> "$GITDIR/harness-dispatch.log" 2>/dev/null || true
fi

echo "exit=$CODE agent=$AGENT model=${MODEL:-default} log=$LOG"
if [ "$FACTSTATUS" -ne 0 ]; then
  echo "--- invalid fact file(s) ---"
  tail -n 15 "$FACTLOG"
fi
if [ "$FIXSTATUS" -ne 0 ]; then
  echo "--- lint problems remaining (not auto-fixable) ---"
  tail -n 25 "$FIXLOG"
fi
echo "--- changed files (git status --short) ---"
git status --short 2>/dev/null | head -n 30
echo "--- log tail ---"
tail -n 30 "$LOG"
[ "$CODE" -eq 0 ] && [ "$FACTSTATUS" -ne 0 ] && exit 4
exit $CODE
