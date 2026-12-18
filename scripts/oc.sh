#!/usr/bin/env bash
# Dispatch one task to an OpenCode agent and print a short result.
# usage: scripts/oc.sh <agent> "<task prompt>" [provider/model]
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

echo "exit=$CODE agent=$AGENT model=${MODEL:-default} log=$LOG"
echo "--- git diff --stat ---"
git diff --stat 2>/dev/null | tail -n 20
echo "--- log tail ---"
tail -n 30 "$LOG"
exit $CODE
