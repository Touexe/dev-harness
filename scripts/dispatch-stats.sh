#!/usr/bin/env bash
# Where does the cheap-model flow leak? Summarizes the dispatch log that scripts/oc.sh writes.
# usage: scripts/dispatch-stats.sh [log-file]     default: <git-dir>/harness-dispatch.log
#
# Shows per agent/model: runs, clean runs, failures. Shows per task: how many dispatches it took.
# A task with 3 or more dispatches is where cost leaks: per the routing rules it should have
# escalated to Sonnet after two failed rounds. Costs no model tokens.
set -uo pipefail

LOG="${1:-}"
if [ -z "$LOG" ]; then
  GITDIR=$(git rev-parse --git-dir 2>/dev/null) || { echo "dispatch-stats: not a git repo and no log given" >&2; exit 2; }
  LOG="$GITDIR/harness-dispatch.log"
fi
DIRECT="$(dirname "$LOG")/harness-direct-edits.log"
[ -s "$LOG" ] || { echo "dispatch-stats: no dispatches logged yet ($LOG)"; [ -s "$DIRECT" ] && echo "direct edits by the main session: $(wc -l < "$DIRECT")"; exit 0; }

DIRECT_COUNT=0; [ -s "$DIRECT" ] && DIRECT_COUNT=$(wc -l < "$DIRECT")
exec python3 -I - "$LOG" "$DIRECT_COUNT" <<'PY'
import sys
from collections import defaultdict

rows = []
for line in open(sys.argv[1]):
    p = line.rstrip("\n").split("\t")
    if len(p) == 7:
        rows.append(p)

by_agent = defaultdict(lambda: [0, 0, 0, 0, 0])  # runs, clean, nonzero exit, lint left, bad facts
by_task = defaultdict(int)
for ts, task, agent, model, code, fix, facts in rows:
    a = by_agent[(agent, model)]
    a[0] += 1
    bad_exit, bad_fix, bad_facts = code != "0", fix != "0", facts != "0"
    a[1] += not (bad_exit or bad_fix or bad_facts)
    a[2] += bad_exit
    a[3] += bad_fix
    a[4] += bad_facts
    if task != "-":
        by_task[task] += 1

print(f"{'agent':22} {'model':28} runs clean exit!=0 lint facts")
for (agent, model), (r, c, e, l, f) in sorted(by_agent.items()):
    print(f"{agent:22} {model:28} {r:4} {c:5} {e:7} {l:4} {f:5}")
print(f"\ndispatches: {len(rows)}   clean: {sum(a[1] for a in by_agent.values())}")
direct = int(sys.argv[2])
print(f"direct edits by the main session (guard bypasses): {direct}" + ("   <- each one is Claude tokens spent on code" if direct else ""))
leaks = sorted(((n, t) for t, n in by_task.items() if n >= 3), reverse=True)
if leaks:
    print("\ntasks with 3+ dispatches (should have escalated to Sonnet after two failed rounds):")
    for n, t in leaks:
        print(f"  task {t}: {n} dispatches")
else:
    print("\nno task needed 3+ dispatches")
PY
