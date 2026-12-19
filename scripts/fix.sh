#!/usr/bin/env bash
# Format and apply SAFE lint fixes to the given files, using the project's stack profile
# (.harness/stack.json, written by scripts/stack.sh). Prints only what is left over.
# usage: scripts/fix.sh [--check] <file>...
#   default  run each stack entry's "fix" command (writes files)
#   --check  run each entry's "check" command instead (no writes; for pre-commit)
# exit 0 = clean (or nothing to do), exit 1 = problems remain that need a human or the strong model.
#
# Used by: the Claude Code PostToolUse hook, scripts/oc.sh (after each OpenCode run),
# the git pre-commit hook, and anything else that wants the same behavior.
# Unsafe lint fixes are never applied here. Tools not installed are skipped with a note.
set -uo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT" || exit 0

MODE=fix
if [ "${1:-}" = "--check" ]; then MODE=check; shift; fi

PROFILE=".harness/stack.json"
if [ ! -f "$PROFILE" ]; then
  echo "fix.sh: no $PROFILE, skipped (run scripts/stack.sh init <part>...)" >&2
  exit 0
fi

exec python3 -I - "$MODE" "$ROOT" "$@" <<'PY'
import fnmatch, json, os, shlex, shutil, subprocess, sys
from pathlib import Path

mode, root, files = sys.argv[1], sys.argv[2], [f for f in sys.argv[3:] if Path(f).is_file()]
prof = json.loads(Path(".harness/stack.json").read_text())
env = dict(os.environ)
env["PATH"] = os.path.join(root, "node_modules", ".bin") + os.pathsep + env.get("PATH", "")
env["PATH"] = os.path.join(root, ".venv", "bin") + os.pathsep + env["PATH"]

status = 0
for entry in prof.get("fix", []):
    cmd = entry.get(mode)
    if not cmd:
        continue
    mine = [f for f in files if any(fnmatch.fnmatch(os.path.basename(f), g) or fnmatch.fnmatch(f, g)
                                    for g in entry["glob"])]
    if not mine:
        continue
    first = shlex.split(cmd.split(";")[0].split("&&")[0])[0] if cmd.strip() else ""
    if first and first not in ("test", "[") and not shutil.which(first, path=env["PATH"]):
        print(f"fix.sh: {first} not found, skipped {len(mine)} file(s)", file=sys.stderr)
        continue
    quoted = " ".join(shlex.quote(f) for f in mine)
    r = subprocess.run(["bash", "-c", cmd.replace("{files}", quoted)], env=env,
                       capture_output=True, text=True)
    if r.returncode != 0:
        status = 1
        out = (r.stdout + r.stderr).strip().splitlines()
        print("\n".join(out[-25:]))
sys.exit(status)
PY
