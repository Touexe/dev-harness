#!/usr/bin/env bash
# Did a worker stay inside its task's Files line? Costs no model tokens.
# usage: scripts/scope-check.sh <change-dir> <task-id> [file...]
#   files default to what differs from HEAD plus untracked files (the tree is clean before a dispatch,
#   so that is exactly what the worker touched).
# exit 0 = every file is in scope, 1 = at least one file is out of scope, 2 = usage error or task not found.
#
# In scope:
#   - every path on the task's `Files:` line. Write paths in backticks; without backticks, path-like words are used.
#     `dir/` (trailing slash) allows everything under dir; `*`, `?` and `[...]` are globs (`*` also crosses `/`).
#     `Files: none` (a read-only task) allows nothing but the fact file.
#   - the task's own fact file: <change-dir>/facts/<task-id>.json
#   - globs in .harness/scope.json {"allow": [...]} for files the toolchain rewrites on its own (for example a
#     generated client). Keep that list short: a new dependency or lockfile change should show up here.
# Not in scope, on purpose: tasks.md (the planner ticks tasks), other tasks' fact files, specs and design.
set -uo pipefail

CHANGE="${1:-}"; TASK="${2:-}"
[ -n "$CHANGE" ] && [ -n "$TASK" ] && [ -f "$CHANGE/tasks.md" ] || {
  echo "usage: scripts/scope-check.sh <change-dir> <task-id> [file...] (needs <change-dir>/tasks.md)"; exit 2; }
shift 2
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT" || exit 2

if [ "$#" -gt 0 ]; then
  FILES=$(printf '%s\n' "$@")
else
  FILES=$({ git diff --name-only HEAD 2>/dev/null; git ls-files -o --exclude-standard 2>/dev/null; } | sort -u)
fi

SCOPE_FILES="$FILES" exec python3 -I - "$CHANGE" "$TASK" <<'PY'
import fnmatch, json, os, re, sys
from pathlib import Path

change, task = Path(sys.argv[1]), sys.argv[2]
files = [l.strip().replace("\\", "/") for l in os.environ.get("SCOPE_FILES", "").splitlines() if l.strip()]

# Same task parsing as plan-check.sh: field lines under the checkbox, continuation lines appended.
fields, cur = {}, False
for line in (change / "tasks.md").read_text().splitlines():
    m = re.match(r"^- \[[ xX]\]\s+(\d+(?:\.\d+)*)\b", line)
    if m:
        cur = m.group(1) == task
        last = None
        continue
    if cur:
        f = re.match(r"^\s+(?:[-*]\s+)?(Agent|Spec|Files|Context|Done when|Depends on)\s*:\s*(.*)", line)
        if f:
            fields[f.group(1)], last = f.group(2).strip(), f.group(1)
        elif line.strip() and line.startswith(" ") and last:
            fields[last] += " " + line.strip()
if "Files" not in fields:
    print(f"scope-check: task {task} not found in {change.as_posix()}/tasks.md, or it has no Files line")
    sys.exit(2)

raw = fields["Files"]
none = bool(re.match(r"^\s*none\b", raw, re.I))
entries = re.findall(r"`([^`]+)`", raw)
if not entries and not none:
    words = [w.strip(".:") for w in re.findall(r"[^\s,;()]+", raw)]
    entries = [w for w in words if "/" in w or "." in w or "*" in w]
entries = [e.strip().removeprefix("./") for e in entries if e.strip()]

allow = list(entries) + [f"{change.as_posix().removeprefix('./').rstrip('/')}/facts/{task}.json"]
cfg = Path(".harness/scope.json")
if cfg.exists():
    try:
        allow += json.loads(cfg.read_text()).get("allow", [])
    except Exception as e:
        print(f"scope-check: ignoring unreadable .harness/scope.json ({e})")

def ok(path):
    for a in allow:
        if a.endswith("/") and path.startswith(a):
            return True
        if any(c in a for c in "*?[") and fnmatch.fnmatchcase(path, a):
            return True
        if path == a:
            return True
    return False

out = [p for p in files if not ok(p)]
for p in out:
    print(f"OUT OF SCOPE {task}: {p}")
if not entries and not none:
    print(f"scope-check: task {task} names no paths on its Files line (allowed: its fact file only)")
print(f"scope-check: {len(files)} files, {len(out)} out of scope")
sys.exit(1 if out else 0)
PY
