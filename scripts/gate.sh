#!/usr/bin/env bash
# Run the project's slow checks from its stack profile (.harness/stack.json) and print only failures.
# Used by test-runner, the git pre-push hook, and humans. Costs no model tokens.
# usage: scripts/gate.sh [name-filter]
# exit 0 = all ran checks passed, 1 = at least one failed.
#
# Each gate entry: {"name", "cmd", "when": [files that must exist], "optional": true to skip if the tool is missing}.
# The API contract check runs last when the profile has a contract mode other than "none".
set -uo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT" || exit 0
PROFILE=".harness/stack.json"
[ -f "$PROFILE" ] || { echo "gate: no $PROFILE (run scripts/stack.sh init <part>...)"; exit 0; }

exec python3 -I - "$ROOT" "${1:-}" <<'PY'
import json, os, shlex, shutil, subprocess, sys
from pathlib import Path

root, filt = sys.argv[1], sys.argv[2]
prof = json.loads(Path(".harness/stack.json").read_text())
env = dict(os.environ)
env["PATH"] = os.pathsep.join([os.path.join(root, ".venv", "bin"), os.path.join(root, "node_modules", ".bin"),
                               env.get("PATH", "")])

gates = list(prof.get("gate", []))
if prof.get("contract", {}).get("mode", "none") != "none" and Path("scripts/check-contract.sh").is_file():
    gates.append({"name": "contract", "cmd": "scripts/check-contract.sh", "when": [prof["contract"].get("spec", "")]})

failed = ran = 0
for g in gates:
    if filt and filt not in g["name"]:
        continue
    when = [w for w in g.get("when", []) if w]
    if when and not any(Path(w).exists() for w in when):
        print(f"skip  {g['name']} (none of {', '.join(when)} exist)")
        continue
    tool = shlex.split(g["cmd"])[0]
    if g.get("optional") and not shutil.which(tool, path=env["PATH"]):
        print(f"skip  {g['name']} ({tool} not installed)")
        continue
    ran += 1
    r = subprocess.run(["bash", "-c", g["cmd"]], env=env, capture_output=True, text=True)
    if r.returncode == 0:
        print(f"pass  {g['name']}")
    else:
        failed += 1
        print(f"FAIL  {g['name']}: {g['cmd']}")
        out = (r.stdout + r.stderr).strip().splitlines()
        for line in out[-15:]:
            print("      " + line)
print(f"gate: {ran} ran, {failed} failed")
sys.exit(1 if failed else 0)
PY
