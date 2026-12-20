#!/usr/bin/env bash
# Claude Code PreToolUse hook for Edit|Write|MultiEdit|NotebookEdit.
# Keeps the main session from writing product code itself: planned tasks go to cheap models through
# oc-dispatch (see AGENTS.md routing). Blocks writes to code files with exit 2 and a message Claude can act on.
#
# Always allowed: docs, specs, config and harness folders (openspec/, docs/, adr/, .harness/, .claude/, .agents/),
# non-code files, and files outside the project.
# Allowed on purpose, for `Agent: claude` tasks, small fixes, or the project's own maintenance:
#   - env HARNESS_ALLOW_DIRECT=1, or
#   - a fresh marker file .harness/allow-direct (written by the main session before dispatching claude-implementer,
#     removed after; ignored once it is 60 minutes old). Every use is appended to .git/harness-direct-edits.log.
# Per-project overrides: .harness/guard.json {"block_ext": [...], "allow_dirs": [...]}.
# This is a guard against habit and drift, not a security boundary: Bash can still write files.
INPUT=$(cat)
command -v python3 >/dev/null 2>&1 || exit 0

PYCODE=$(cat <<'PY'
import json, os, sys, time
from pathlib import Path

try:
    data = json.loads(os.environ["HOOK_INPUT"])
except Exception:
    sys.exit(0)
ti = data.get("tool_input", {}) or {}
target = ti.get("file_path") or ti.get("notebook_path") or ""
if not target:
    sys.exit(0)

root = Path(os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd") or os.getcwd()).resolve()
try:
    rel = Path(target).resolve().relative_to(root)
except ValueError:
    sys.exit(0)  # outside the project

BLOCK_EXT = {".py", ".go", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".rs", ".java", ".kt", ".rb", ".php",
             ".c", ".cc", ".cpp", ".h", ".hpp", ".cs", ".swift", ".sql", ".vue", ".svelte", ".css", ".scss", ".html"}
ALLOW_DIRS = ["openspec", "docs", "adr", ".harness", ".claude", ".agents"]
cfg = root / ".harness" / "guard.json"
if cfg.is_file():
    try:
        c = json.loads(cfg.read_text())
        BLOCK_EXT = set(c.get("block_ext", BLOCK_EXT))
        ALLOW_DIRS = list(c.get("allow_dirs", ALLOW_DIRS))
    except Exception:
        pass

if rel.suffix.lower() not in BLOCK_EXT or (rel.parts and rel.parts[0] in ALLOW_DIRS):
    sys.exit(0)

def log(why):
    gd = root / ".git"
    if gd.is_dir():
        with open(gd / "harness-direct-edits.log", "a") as f:
            f.write(f"{time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}\t{why}\t{rel}\n")

if os.environ.get("HARNESS_ALLOW_DIRECT") == "1":
    log("env"); sys.exit(0)
marker = root / ".harness" / "allow-direct"
if marker.is_file() and time.time() - marker.stat().st_mtime < 3600:
    log("marker"); sys.exit(0)

sys.stderr.write(
    f"Blocked: direct edit of {rel}. In this harness the main session does not write product code. "
    "Dispatch the task to a cheap model: OC_TASK=<id> scripts/oc.sh senior-dev '<prompt>' via the oc-dispatch subagent. "
    "For an `Agent: claude` task, write .harness/allow-direct (one line: why), dispatch the claude-implementer subagent, "
    "then delete the marker. For a genuinely small fix, ask the user before using the marker.\n")
sys.exit(2)
PY
)
HOOK_INPUT="$INPUT" exec python3 -I -c "$PYCODE"
