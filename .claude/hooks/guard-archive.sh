#!/usr/bin/env bash
# Claude Code PreToolUse hook for Bash.
# Keeps the main session from running `openspec archive` itself: archiving goes through the closeout-clerk
# subagent (Haiku). Blocks the command with exit 2 and a message Claude can act on.
# Allowed on purpose:
#   - env HARNESS_ALLOW_ARCHIVE=1, or
#   - a fresh marker .harness/allow-archive (written by closeout-clerk right before it archives, removed after;
#     ignored once it is 15 minutes old). Every use is appended to .git/harness-direct-edits.log.
# A guard against habit, not a security boundary: a session can still write the marker or run the CLI another way.
INPUT=$(cat)
command -v python3 >/dev/null 2>&1 || exit 0

PYCODE=$(cat <<'PY'
import json, os, re, sys, time
from pathlib import Path

try:
    data = json.loads(os.environ["HOOK_INPUT"])
except Exception:
    sys.exit(0)
cmd = (data.get("tool_input", {}) or {}).get("command", "") or ""
if not re.search(r"(^|[;&|(\s])openspec\s+(?:--?\S+(?:\s+[^-\s]\S*)?\s+)*archive\b", cmd):
    sys.exit(0)

root = Path(os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd") or os.getcwd()).resolve()

def log(why):
    gd = root / ".git"
    if gd.is_dir():
        with open(gd / "harness-direct-edits.log", "a") as f:
            f.write(f"{time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}\t{why}\topenspec archive\n")

if os.environ.get("HARNESS_ALLOW_ARCHIVE") == "1":
    log("archive-env"); sys.exit(0)
marker = root / ".harness" / "allow-archive"
if marker.is_file() and time.time() - marker.stat().st_mtime < 900:
    log("archive-marker"); sys.exit(0)

sys.stderr.write(
    "Blocked: `openspec archive` in the main session. Archiving goes through the closeout-clerk subagent (Haiku): "
    "dispatch it with the change name. If it stops on an error, fix that error, then dispatch it again. "
    "For a genuine exception, ask the user before using HARNESS_ALLOW_ARCHIVE=1.\n")
sys.exit(2)
PY
)
HOOK_INPUT="$INPUT" exec python3 -I -c "$PYCODE"
