#!/usr/bin/env bash
# Dispatch one task to an OpenCode agent and print a short result.
# usage: [OC_TASK=<tasks.md id>] [OC_CHANGE=openspec/changes/<name>] scripts/oc.sh <agent> "<task prompt>" [provider/model]
#
# Model resolution: arg 3 > tier env var (LIGHT changes only) > per-agent env var > the agent's own configured model.
#   OC_DEV_MODEL     for senior-dev            OC_DEV_MODEL_LIGHT  for senior-dev on a TIER: LIGHT change
#   OC_QA_MODEL      for senior-qa             OC_QA_MODEL_LIGHT   for senior-qa on a TIER: LIGHT change
#   OC_REVIEW_MODEL  for adversarial-reviewer  OC_REVIEW_MODEL_LIGHT for adversarial-reviewer on a TIER: LIGHT change
# The reviewer must differ from the senior-dev model of the same tier: if they resolve to the same model, exit 6.
# Pass OC_CHANGE for per-task diff reviews so the reviewer is picked by the same tier as the author.
# The tier is the `TIER: LIGHT | FULL` line in $OC_CHANGE/design.md. No line, or no OC_CHANGE, means FULL.
#
# With OC_CHANGE and OC_TASK set, every file the run changed is checked against the task's Files line
# (scripts/scope-check.sh). Exit codes: the agent's own non-zero exit first, then 4 = invalid fact file,
# 5 = files changed outside the task's Files line (nothing is reverted: the planner decides).
# A run that stalls is cut off after OC_TIMEOUT seconds (default 540, 0 = no limit). It exits
# 124, its whole process tree is killed, it is logged like any other failed run, and its partial work stays in the tree. The default sits under the
# 10 minute Bash limit of the oc-dispatch subagent, so the harness reports the stall instead of the caller killing it.
# Every run's event stream is saved to .git/harness-traces/ (read it with scripts/oc-trace.sh); OC_TRACE=0 disables.
# Check flags on your version: opencode run --help
set -uo pipefail

AGENT="${1:?usage: oc.sh <agent> \"<task>\" [model]}"
TASK="${2:?missing task prompt}"
MODEL="${3:-}"
CHANGE_DIR="${OC_CHANGE:-}"
CHANGE_DIR="${CHANGE_DIR%/}"

TIER=FULL
if [ -n "$CHANGE_DIR" ] && [ -f "$CHANGE_DIR/design.md" ] && grep -qE '^TIER:[[:space:]]*LIGHT[[:space:]]*$' "$CHANGE_DIR/design.md"; then
  TIER=LIGHT
fi

if [ -z "$MODEL" ]; then
  case "$AGENT" in
    senior-dev)           MODEL="${OC_DEV_MODEL:-}"; [ "$TIER" = LIGHT ] && MODEL="${OC_DEV_MODEL_LIGHT:-$MODEL}" ;;
    senior-qa)            MODEL="${OC_QA_MODEL:-}";  [ "$TIER" = LIGHT ] && MODEL="${OC_QA_MODEL_LIGHT:-$MODEL}" ;;
    adversarial-reviewer) MODEL="${OC_REVIEW_MODEL:-}"; [ "$TIER" = LIGHT ] && MODEL="${OC_REVIEW_MODEL_LIGHT:-$MODEL}" ;;
  esac
  # The reviewer must be a different model from the one that wrote the diff. Swapping only one side on a LIGHT change
  # (for example OC_DEV_MODEL_LIGHT without OC_REVIEW_MODEL_LIGHT) would make them the same.
  if [ "$AGENT" = adversarial-reviewer ] && [ -n "$MODEL" ]; then
    AUTHOR="${OC_DEV_MODEL:-}"; [ "$TIER" = LIGHT ] && AUTHOR="${OC_DEV_MODEL_LIGHT:-$AUTHOR}"
    if [ "$MODEL" = "$AUTHOR" ]; then
      VAR=OC_REVIEW_MODEL; [ "$TIER" = LIGHT ] && VAR=OC_REVIEW_MODEL_LIGHT
      echo "exit=6 refused: reviewer model $MODEL is the senior-dev model for a $TIER change. Set $VAR to a different model (or pass one as arg 3)."
      exit 6
    fi
  fi
fi

# Safety: require a clean tree so a bad run is one `git reset --hard` away.
# Exception: a fix round. When the previous run for the SAME task left lint problems it could not auto-fix, the tree
# is dirty with that run's files and the commit hook will not accept them. The run records them in
# .git/harness-pending-fix; a dispatch for the same task is allowed while every dirty file is on that list.
GITDIR=$(git rev-parse --git-dir 2>/dev/null || true)
PENDING="${GITDIR:+$GITDIR/harness-pending-fix}"
dirty_files() { { git diff --name-only HEAD 2>/dev/null; git ls-files -o --exclude-standard 2>/dev/null; } | sort -u; }
if [ "${OC_ALLOW_DIRTY:-0}" != "1" ] && [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  CONT=0
  if [ -n "$PENDING" ] && [ -f "$PENDING" ] && [ "$(head -n 1 "$PENDING")" = "${OC_TASK:--}" ]; then
    if [ -z "$(dirty_files | grep -vxFf <(tail -n +2 "$PENDING") || true)" ]; then CONT=1; fi
  fi
  if [ "$CONT" -eq 1 ]; then
    echo "continuing fix round for task ${OC_TASK:--} (tree holds only the previous run's files)"
  else
    echo "exit=3 refused: uncommitted changes. Commit first (or set OC_ALLOW_DIRTY=1)."
    exit 3
  fi
fi

ARGS=(run --agent "$AGENT")
[ -n "$MODEL" ] && ARGS+=(-m "$MODEL")

# Trace: the run's JSON event stream (tool calls with start and end times, steps, tokens) is kept in
# .git/harness-traces/<UTC time>-<task>-<agent>.jsonl so a slow or odd run can be read later with scripts/oc-trace.sh.
# OC_TRACE=0 turns it off (plain output in /tmp, as before). The newest OC_TRACE_KEEP (default 300) are kept, this run included.
TRACE=0
if [ "${OC_TRACE:-1}" != 0 ] && [ -n "$GITDIR" ] && [ -x "$(dirname "$0")/oc-trace.sh" ]; then
  TRACEDIR="${OC_TRACE_DIR:-$GITDIR/harness-traces}"
  if mkdir -p "$TRACEDIR" 2>/dev/null; then
    LOG="$TRACEDIR/$(date -u +%Y%m%dT%H%M%SZ)-${OC_TASK:--}-$AGENT.jsonl"
    TRACE=1
    ARGS+=(--format json)
    KEEP="${OC_TRACE_KEEP:-300}"
    case "$KEEP" in ''|*[!0-9]*) KEEP=300 ;; esac
    # shellcheck disable=SC2012
    ls -1t "$TRACEDIR"/*.jsonl 2>/dev/null | tail -n +"$KEEP" | xargs -d '\n' rm -f 2>/dev/null || true
  fi
fi
[ "$TRACE" -eq 1 ] || LOG=$(mktemp /tmp/oc-XXXXXX.log)
OC_START=$SECONDS
OC_TIMEOUT="${OC_TIMEOUT:-540}"
case "$OC_TIMEOUT" in ''|*[!0-9]*) OC_TIMEOUT=540 ;; esac
# Stop a run and everything it started. On Windows opencode is a native child of a shim, so killing the shell's
# child is not enough: taskkill /T takes the whole tree (a stalled worker must not keep writing into the tree).
kill_tree() {
  local winpid=""
  [ -r "/proc/$1/winpid" ] && winpid="$(cat "/proc/$1/winpid" 2>/dev/null)"
  if [ -n "$winpid" ] && command -v taskkill >/dev/null 2>&1; then
    taskkill //F //T //PID "$winpid" >/dev/null 2>&1
  else
    command -v pkill >/dev/null 2>&1 && pkill -TERM -P "$1" 2>/dev/null
    kill -TERM "$1" 2>/dev/null
    sleep 2
    command -v pkill >/dev/null 2>&1 && pkill -KILL -P "$1" 2>/dev/null
    kill -KILL "$1" 2>/dev/null
  fi
  return 0
}
opencode "${ARGS[@]}" "$TASK" > "$LOG" 2>&1 &
OC_PID=$!
while kill -0 "$OC_PID" 2>/dev/null; do
  if [ "$OC_TIMEOUT" -gt 0 ] && [ $((SECONDS - OC_START)) -ge "$OC_TIMEOUT" ]; then
    kill_tree "$OC_PID"
    wait "$OC_PID" 2>/dev/null
    OC_STALLED=1
    break
  fi
  sleep 1
done
if [ "${OC_STALLED:-0}" = 1 ]; then CODE=124; else wait "$OC_PID"; CODE=$?; fi
OC_ELAPSED=$((SECONDS - OC_START))
[ "$CODE" -eq 124 ] && echo "stalled: opencode produced no result within ${OC_TIMEOUT}s and was stopped (OC_TIMEOUT). Retry the task, or split it."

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

# Scope: every file the run changed must be on the task's Files line. Reviews of drafts have no task and are skipped.
SCOPESTATUS=0
SCOPELOG=$(mktemp /tmp/oc-scope-XXXXXX.log)
if [ -n "$CHANGE_DIR" ] && [ -n "${OC_TASK:-}" ] && [ "$AGENT" != "adversarial-reviewer" ] \
   && [ -x "$(dirname "$0")/scope-check.sh" ]; then
  "$(dirname "$0")/scope-check.sh" "$CHANGE_DIR" "$OC_TASK" > "$SCOPELOG" 2>&1 || SCOPESTATUS=$?
fi

# Remember a run that left lint problems or files outside its scope, so the next dispatch for this task may be a fix
# round on a dirty tree (the planner removes the strays, or extends Files, and runs the task again).
if [ -n "$PENDING" ]; then
  if [ "$FIXSTATUS" -ne 0 ] || [ "$SCOPESTATUS" -eq 1 ]; then
    { echo "${OC_TASK:--}"; dirty_files; } > "$PENDING" 2>/dev/null || true
  else
    rm -f "$PENDING"
  fi
fi

# One line per dispatch for scripts/dispatch-stats.sh. Kept inside .git so it never dirties the tree
# (a dirty tree makes the next dispatch refuse). OC_TASK is the tasks.md id, e.g. 1.2.
if [ -n "$GITDIR" ]; then
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "${OC_TASK:--}" "$AGENT" "${MODEL:-default}" \
    "$CODE" "$FIXSTATUS" "$FACTSTATUS" "$SCOPESTATUS" >> "$GITDIR/harness-dispatch.log" 2>/dev/null || true
  # how long the opencode run itself took (end time, task, agent, seconds), to tell a slow worker from a slow caller
  # the 5th column is the trace file name (empty when tracing is off)
  printf '%s\t%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ)" "${OC_TASK:--}" "$AGENT" "$OC_ELAPSED" \
    "$([ "$TRACE" -eq 1 ] && basename "$LOG")" >> "$GITDIR/harness-dispatch-times.log" 2>/dev/null || true
fi

echo "exit=$CODE agent=$AGENT model=${MODEL:-default} tier=$TIER elapsed=${OC_ELAPSED}s log=$LOG"
if [ "$FACTSTATUS" -ne 0 ]; then
  echo "--- invalid fact file(s) ---"
  tail -n 15 "$FACTLOG"
fi
if [ "$SCOPESTATUS" -ne 0 ]; then
  echo "--- files changed outside the task's Files line ---"
  tail -n 20 "$SCOPELOG"
fi
if [ "$FIXSTATUS" -ne 0 ]; then
  echo "--- lint problems remaining (not auto-fixable) ---"
  tail -n 25 "$FIXLOG"
  echo "--- do not commit: re-dispatch the same task as a fix round with the lint output above (the dirty tree is allowed) ---"
fi
echo "--- changed files (git status --short) ---"
git status --short 2>/dev/null | head -n 30
if [ "$TRACE" -eq 1 ]; then
  echo "--- worker output and trace summary ---"
  "$(dirname "$0")/oc-trace.sh" --tail "$LOG" 2>&1 || tail -n 30 "$LOG"
else
  echo "--- log tail ---"
  tail -n 30 "$LOG"
fi
[ "$CODE" -eq 0 ] && [ "$FACTSTATUS" -ne 0 ] && exit 4
[ "$CODE" -eq 0 ] && [ "$SCOPESTATUS" -eq 1 ] && exit 5
exit $CODE
