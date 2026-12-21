#!/usr/bin/env bash
# Claude Code PreToolUse hook for Bash.
# Keeps the main session from running `openspec archive` itself (only a real invocation; mentions in echo, heredocs or commit messages pass): archiving goes through the closeout-clerk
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
import shlex

WRAPPERS = {"sudo", "env", "command", "time", "nohup", "exec", "npx", "bunx", "pnpx"}
SHELLS = {"sh", "bash", "zsh", "dash"}

def strip_heredocs(text):
    pat = re.compile(r"(<<-?\s*(['\"]?)(\w+)\2[^\n]*\n)(.*?)(\n[ \t]*\3[ \t]*(?:\n|$))", re.S)
    return pat.sub(lambda m: m.group(1) + m.group(5), text)

def is_archive_call(text, depth=0):
    # True only when `openspec ... archive` is actually invoked: at command position, not when the words
    # appear inside quotes, a heredoc, a commit message or an echo.
    try:
        lex = shlex.shlex(strip_heredocs(text), posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        toks = list(lex)
    except ValueError:
        return bool(re.search(r"(^|[;&|(\s])openspec\s+(?:--?\S+\s+)*archive\b", text))  # unparseable: stay strict
    ops = {";", "&&", "||", "|", "&", "(", ")", "|&", ";;"}
    i, n = 0, len(toks)
    at_start = True
    while i < n:
        t = toks[i]
        if t in ops or set(t) <= set(";&|()<>"):
            at_start = True
            i += 1
            continue
        if not at_start:
            i += 1
            continue
        # command position: skip env assignments and wrappers
        j = i
        while j < n and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", toks[j]) or toks[j].rsplit("/", 1)[-1] in WRAPPERS or toks[j] in ("exec", "exec")):
            j += 1
        if j < n and toks[j].rsplit("/", 1)[-1] in ("pnpm", "npm", "yarn"):
            k = j + 1
            if k < n and toks[k] in ("exec", "dlx", "x"):
                j = k + 1
        if j < n:
            prog = toks[j].rsplit("/", 1)[-1]
            args = []
            k = j + 1
            while k < n and not (toks[k] in ops or set(toks[k]) <= set(";&|()<>")):
                args.append(toks[k]); k += 1
            if prog in ("openspec", "openspec.cmd") and "archive" in args[:4]:
                return True
            if prog in SHELLS and depth < 2:
                for a, b in zip(args, args[1:]):
                    if a.startswith("-") and "c" in a and is_archive_call(b, depth + 1):
                        return True
            if prog == "eval" and depth < 2 and args and is_archive_call(" ".join(args), depth + 1):
                return True
            i = k
        else:
            i = j
        at_start = False
    return False

if not is_archive_call(cmd):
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
