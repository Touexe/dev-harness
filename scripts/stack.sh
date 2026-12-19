#!/usr/bin/env bash
# Compose the project's stack profile from reusable parts in stacks/ and write .harness/stack.json.
# The scripts (fix.sh, gate.sh, check-contract.sh) and the agents read that one file.
#
# usage:
#   scripts/stack.sh list                          available parts
#   scripts/stack.sh init <part>... [--force]      e.g. init backend-fastapi frontend-tanstack
#   scripts/stack.sh show                          print the active profile in brief
#
# Parts live in stacks/*.json in the dev-harness clone; run this from the project root (as
# ../dev-harness/scripts/stack.sh) or set HARNESS_HOME. See stacks/README.md to add your own stack.
# After init, edit .harness/stack.json freely: it is the project's own config. Requires python3.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
CMD="${1:-}"
[ -n "$CMD" ] || { sed -n '2,12p' "$0"; exit 2; }
shift

exec python3 -I - "$HERE" "$CMD" "$@" <<'PY'
import json, shutil, sys
from pathlib import Path

import os
here = Path(sys.argv[1])
# Parts live in the harness clone (not copied into projects). Order: next to this script, $HARNESS_HOME,
# ../dev-harness. Project config goes to ./.harness/stack.json relative to the current directory.
candidates = [here.parent, Path(os.environ.get("HARNESS_HOME", "/nonexistent")), Path("../dev-harness")]
root = next((c for c in candidates if (c / "stacks").is_dir()), None)
if root is None:
    print("stack.sh: cannot find the stacks/ folder; set HARNESS_HOME to your dev-harness clone", file=sys.stderr)
    sys.exit(2)
parts_dir = root / "stacks"
cmd, args = sys.argv[2], sys.argv[3:]
target = Path(".harness/stack.json")


def load_parts():
    out = {}
    for p in sorted(parts_dir.glob("*.json")):
        out[p.stem] = json.loads(p.read_text())
    return out


def merge(parts):
    prof = {"stack": [p["name"] for p in parts], "contract": {"mode": "none"}, "fix": [], "gate": [],
            "commands": {}, "notes": []}
    spec = gen = client = None
    for p in parts:
        c = p.get("contract", {})
        if c.get("mode"):
            prof["contract"]["mode"] = c["mode"]
            spec, gen = c.get("spec"), c.get("gen")
        if c.get("client_gen"):
            client = c["client_gen"]
        if c.get("note"):
            prof["notes"].append(f"{p['name']}: {c['note']}")
        prof["fix"] += p.get("fix", [])
        prof["gate"] += p.get("gate", [])
        for k, v in p.get("commands", {}).items():
            prof["commands"][f"{p['kind']}-{k}" if k in prof["commands"] else k] = v
    if prof["contract"]["mode"] != "none":
        prof["contract"]["spec"] = spec
        steps = [gen] if gen else []
        if client:
            steps.append(client.replace("{spec}", spec or ""))
        prof["contract"]["gen"] = " && ".join(steps)
    return prof


if cmd == "list":
    for name, p in load_parts().items():
        c = p.get("contract", {}).get("mode", "")
        print(f"{name:20} {p['kind']:9} {('contract: ' + c) if c else ''}")
    sys.exit(0)

if cmd == "show":
    if not target.is_file():
        print("no .harness/stack.json (run: scripts/stack.sh init <part>...)")
        sys.exit(1)
    prof = json.loads(target.read_text())
    print("stack:", " + ".join(prof.get("stack", [])) or "(custom)")
    print("contract:", prof.get("contract", {}).get("mode", "none"), prof.get("contract", {}).get("spec", ""))
    print("fix globs:", ", ".join(g for f in prof.get("fix", []) for g in f["glob"]))
    print("gate:", ", ".join(g["name"] for g in prof.get("gate", [])))
    sys.exit(0)

if cmd == "init":
    force = "--force" in args
    names = [a for a in args if a != "--force"]
    if not names:
        print("init: give at least one part (see: scripts/stack.sh list)", file=sys.stderr)
        sys.exit(2)
    avail = load_parts()
    missing = [n for n in names if n not in avail]
    if missing:
        print(f"init: unknown part(s): {', '.join(missing)}. Available: {', '.join(avail)}", file=sys.stderr)
        sys.exit(2)
    parts = [avail[n] for n in names]
    backends = [p["name"] for p in parts if p["kind"] == "backend"]
    if len(backends) > 1:
        print(f"init: choose one backend, got {', '.join(backends)}", file=sys.stderr)
        sys.exit(2)
    if target.exists() and not force:
        print(f"init: {target} exists; use --force to replace it (it may hold your edits)", file=sys.stderr)
        sys.exit(1)
    target.parent.mkdir(exist_ok=True)
    target.write_text(json.dumps(merge(parts), indent=2) + "\n")
    print(f"wrote {target}")
    for p in parts:
        for f in p.get("files", []):
            dst = Path(f["to"])
            if dst.exists():
                print(f"kept existing {dst}")
            else:
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(root / "stacks" / f["from"], dst)
                print(f"copied {dst}")
        for t in p.get("templates", []):
            print(f"note: {p['name']} uses the template {t} (bootstrap copies it)")
    sys.exit(0)

print(f"unknown command '{cmd}' (list|init|show)", file=sys.stderr)
sys.exit(2)
PY
