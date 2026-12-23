#!/usr/bin/env bash
# Where does the cheap-model flow leak? Summarizes the dispatch log that scripts/oc.sh writes.
# usage: scripts/dispatch-stats.sh [log-file]     default: <git-dir>/harness-dispatch.log
#
# Shows per agent/model: runs, clean runs, failures. Shows rework per (task, agent): a normal task is one dev run,
# then at most one QA run and one review, so the same agent running a task 3 or more times means rounds were
# failing and, per the routing rules, it should have escalated to Sonnet after two failed rounds.
# Guard log: direct edits (Claude spent tokens on code) are counted apart from archives (normal clerk work).
# Costs no model tokens.
set -uo pipefail

LOG="${1:-}"
if [ -z "$LOG" ]; then
  GITDIR=$(git rev-parse --git-dir 2>/dev/null) || { echo "dispatch-stats: not a git repo and no log given" >&2; exit 2; }
  LOG="$GITDIR/harness-dispatch.log"
fi
DIRECT="$(dirname "$LOG")/harness-direct-edits.log"
[ -s "$LOG" ] || { echo "dispatch-stats: no dispatches logged yet ($LOG)"; [ -s "$DIRECT" ] && echo "direct edits: $(awk -F'\t' '$2 !~ /^archive/' "$DIRECT" | wc -l)   archives: $(awk -F'\t' '$2 ~ /^archive/' "$DIRECT" | wc -l)"; exit 0; }

exec python3 -I - "$LOG" "$DIRECT" "$(dirname "$LOG")/harness-dispatch-times.log" <<'PY'
import sys
from collections import defaultdict

rows = []
for line in open(sys.argv[1]):
    p = line.rstrip("\n").split("\t")
    if len(p) == 7:  # logs written before the scope column
        p.append("0")
    if len(p) == 8:
        rows.append(p)

by_agent = defaultdict(lambda: [0, 0, 0, 0, 0, 0])  # runs, clean, nonzero exit, lint left, bad facts, out of scope
by_task = defaultdict(int)  # (task, agent) -> dispatches
for ts, task, agent, model, code, fix, facts, scope in rows:
    a = by_agent[(agent, model)]
    a[0] += 1
    bad_exit, bad_fix, bad_facts, bad_scope = code != "0", fix != "0", facts != "0", scope == "1"
    a[1] += not (bad_exit or bad_fix or bad_facts or bad_scope)
    a[2] += bad_exit
    a[3] += bad_fix
    a[4] += bad_facts
    a[5] += bad_scope
    if task != "-":
        by_task[(task, agent)] += 1

print(f"{'agent':22} {'model':28} runs clean exit!=0 lint facts scope")
for (agent, model), (r, c, e, l, f, o) in sorted(by_agent.items()):
    print(f"{agent:22} {model:28} {r:4} {c:5} {e:7} {l:4} {f:5} {o:5}")
print(f"\ndispatches: {len(rows)}   clean: {sum(a[1] for a in by_agent.values())}")
edits = archives = 0
try:
    for line in open(sys.argv[2]):
        parts = line.rstrip("\n").split("\t")
        if len(parts) >= 2:
            if parts[1].startswith("archive"):
                archives += 1
            else:
                edits += 1
except FileNotFoundError:
    pass
print(f"direct edits by Claude: {edits}" + ("   <- each one is Claude tokens spent on code" if edits else ""))
print(f"archives run by the clerk: {archives}")
leaks = sorted(((n, t, a) for (t, a), n in by_task.items() if n >= 3), reverse=True)
if leaks:
    print("\nrework: the same agent ran the same task 3+ times (should have escalated to Sonnet after two failed rounds):")
    for n, t, a in leaks:
        print(f"  task {t} {a}: {n} runs")
else:
    print("\nno agent needed 3+ runs on one task")

# Worker time (seconds the opencode run itself took, from oc.sh's times log). Wall time between dispatches that is
# not in here is the caller: Claude, the gate, commits and reviews waiting on each other.
times = []
try:
    for line in open(sys.argv[3]):
        p = line.rstrip("\n").split("\t")
        if len(p) >= 4 and p[3].isdigit():
            times.append((int(p[3]), p[1], p[2], p[4] if len(p) > 4 else ""))
except FileNotFoundError:
    pass
if times:
    per = defaultdict(lambda: [0, 0])
    for sec, task, agent, trace in times:
        per[agent][0] += 1
        per[agent][1] += sec
    total = sum(v[1] for v in per.values())
    print(f"\nworker time: {total // 60}m{total % 60:02d}s over {len(times)} runs")
    for agent, (n, sec) in sorted(per.items(), key=lambda kv: -kv[1][1]):
        print(f"  {agent:22} {n:3} runs  {sec // 60}m{sec % 60:02d}s  avg {sec // n}s")
    print("slowest runs (read one with: scripts/oc-trace.sh <trace file>):")
    for sec, task, agent, trace in sorted(times, reverse=True)[:5]:
        print(f"  {sec:5}s  task {task:5} {agent:22} {trace or '(not traced)'}")
PY
