#!/usr/bin/env bash
# Validate the epic breakdown in PRD.md. Used by /bootstrap as its strict-output gate:
# on failure the bootstrap skill fixes the PRD once and re-runs this; a second failure stops with the errors.
# usage: scripts/check-epics.sh [PRD.md]
# exit 0 = valid, 1 = problems (printed), 2 = usage
#
# Rules: unique ids E01..; every epic has Outcome, In scope, Out of scope, Depends on, UI impact, Risk and
# at least one candidate story; dependencies exist and point backwards only (so no cycles); E01 depends on
# nothing; outcomes must not be a layer ("Backend", "Frontend", "Database", "API", "UI" alone). Status is
# planned|active|done|cut|deferred; cut and deferred epics need a Reason; a live epic cannot depend on a cut one.
set -uo pipefail

PRD="${1:-PRD.md}"
[ -f "$PRD" ] || { echo "check-epics: $PRD not found" >&2; exit 2; }

exec python3 -I - "$PRD" <<'PY'
import re, sys
from pathlib import Path

text = Path(sys.argv[1]).read_text()
m = re.search(r"^## 4\. Epics\s*$(.*?)(?=^## \d+\. |\Z)", text, re.M | re.S)
if not m:
    print("EPICS: no '## 4. Epics' section")
    sys.exit(1)
body = m.group(1)

parts = re.split(r"^### (E\d+)\b[ \t]*(.*)$", body, flags=re.M)
epics = []  # (id, name, block)
for i in range(1, len(parts), 3):
    epics.append((parts[i], parts[i + 1].strip(), parts[i + 2]))

errs = []
if not epics:
    errs.append("no epics found (expected '### E01 Name' headings)")

LAYERS = {"backend", "frontend", "database", "db", "api", "ui", "infrastructure", "infra", "server", "client"}
FIELDS = ["Outcome", "In scope", "Out of scope", "Depends on", "UI impact", "Risk", "Status"]
STATUSES = {"planned", "active", "done", "cut", "deferred"}
status = {}
seen, order = set(), {}
for idx, (eid, name, block) in enumerate(epics):
    if eid in seen:
        errs.append(f"{eid}: duplicate id")
    seen.add(eid)
    order[eid] = idx
    if not name or name.startswith("{{"):
        errs.append(f"{eid}: missing or placeholder name")
    if name.lower() in LAYERS:
        errs.append(f"{eid}: '{name}' is a layer, not a user-visible outcome")
    vals = {}
    for f in FIELDS:
        fm = re.search(rf"^- \*\*{re.escape(f)}:\*\*[ \t]*(.*)$", block, re.M)
        if not fm or not fm.group(1).strip():
            errs.append(f"{eid}: missing field '{f}'")
        else:
            vals[f] = fm.group(1).strip()
            if "{{" in vals[f]:
                errs.append(f"{eid}: field '{f}' still has a placeholder")
    if vals.get("Outcome", "").lower() in LAYERS:
        errs.append(f"{eid}: outcome is a layer")
    if vals.get("UI impact") and vals["UI impact"].lower() not in {"none", "minor", "major"}:
        errs.append(f"{eid}: UI impact must be none, minor or major")
    if vals.get("Risk") and vals["Risk"].lower() not in {"low", "med", "high"}:
        errs.append(f"{eid}: Risk must be low, med or high")
    st = vals.get("Status", "").lower()
    if st:
        status[eid] = st
        if st not in STATUSES:
            errs.append(f"{eid}: Status must be one of {sorted(STATUSES)}")
        if st in {"cut", "deferred"}:
            rm = re.search(r"^- \*\*Reason:\*\*[ \t]*(.*)$", block, re.M)
            if not rm or not rm.group(1).strip():
                errs.append(f"{eid}: {st} epic needs a '- **Reason:**' line")
    stories = re.search(r"Candidate stories:\*\*\s*\n((?:[ \t]+- .+\n?)+)", block)
    if not stories:
        if status.get(eid) != "cut":
            errs.append(f"{eid}: needs at least one candidate story")
    elif "{{" in stories.group(1):
        errs.append(f"{eid}: candidate stories still have placeholders")

for eid, name, block in epics:
    dm = re.search(r"^- \*\*Depends on:\*\*[ \t]*(.*)$", block, re.M)
    if not dm:
        continue
    deps = dm.group(1).strip()
    if deps.lower() in {"none", ""}:
        ids = []
    else:
        ids = re.findall(r"E\d+", deps)
        if not ids:
            errs.append(f"{eid}: Depends on must be 'none' or epic ids")
    if order[eid] == 0 and ids:
        errs.append(f"{eid}: first epic must depend on none")
    for d in ids:
        if d not in order:
            errs.append(f"{eid}: depends on unknown {d}")
        elif status.get(d) == "cut" and status.get(eid) not in {"cut", "deferred"}:
            errs.append(f"{eid}: depends on {d}, which is cut; remove or replace the dependency")
        elif order[d] >= order[eid]:
            errs.append(f"{eid}: depends on {d}, which is not earlier in the list (forward dependency or cycle)")

if errs:
    for e in errs:
        print(f"EPICS: {e}")
    print(f"check-epics: {len(errs)} problem(s)")
    sys.exit(1)
print(f"check-epics: {len(epics)} epics valid")
PY
