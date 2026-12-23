#!/usr/bin/env bash
# Read what an OpenCode worker did, from the event stream that scripts/oc.sh saves for every run.
# Costs no model tokens. Needs python3.
#
# usage:
#   scripts/oc-trace.sh list [N]            the last N runs (default 20), one line each
#   scripts/oc-trace.sh <task-id> [agent]   every run of that task, then the detail of the latest
#   scripts/oc-trace.sh <trace-file>        detail of one run
#   scripts/oc-trace.sh --tail <trace-file> short human summary (what oc.sh prints after a run)
#
# Traces live in <git-dir>/harness-traces/<UTC time>-<task>-<agent>.jsonl (override: OC_TRACE_DIR).
# Each line is one event from `opencode run --format json`: step_start, tool_use (with start and end time, tool,
# input, status), step_finish (tokens), text. Lines that are not JSON (startup errors) are kept and shown as is.
#
# Reading the output: "model wait" is wall time minus the time any tool was running, so it is the model thinking
# or waiting on the provider. "gaps" are the longest silences between events. A long gap before a tool call is a slow
# model; a long tool is a slow command (look at the shell list). Everything shown is data from the worker's run.
set -uo pipefail

MODE="${1:-}"
[ -n "$MODE" ] || { sed -n '2,19p' "$0"; exit 2; }
DIR="${OC_TRACE_DIR:-}"
if [ -z "$DIR" ]; then
  GITDIR=$(git rev-parse --git-dir 2>/dev/null) || GITDIR=""
  DIR="${GITDIR:+$GITDIR/harness-traces}"
fi

exec python3 -I - "$DIR" "$@" <<'PY'
import json, os, re, sys
from pathlib import Path

tracedir = sys.argv[1]
args = sys.argv[2:]

TEST_RE = re.compile(r"\b(test|tests|vitest|jest|pytest|go test|cargo test|mocha|tsc|typecheck|lint|eslint|build|gate\.sh)\b")
WRITE_TOOLS = {"write", "edit", "patch", "apply_patch", "multiedit"}


def short(s, n=90):
    s = " ".join(str(s).split())
    return s if len(s) <= n else s[: n - 1] + "…"


def load(path):
    events, raw = [], []
    for line in Path(path).read_text(errors="replace").splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            e = json.loads(line)
            if isinstance(e, dict):
                events.append(e)
                continue
        except Exception:
            pass
        raw.append(line)
    return events, raw


def exit_of(state):
    for src in (state.get("metadata") or {}, state):
        if isinstance(src, dict) and "exit" in src:
            return src["exit"]
    return None


def analyze(path):
    events, raw = load(path)
    tools, texts, finishes, points, errors = [], [], [], [], []
    stamps = []
    for e in events:
        ts, typ, part = e.get("timestamp"), e.get("type", "?"), e.get("part") or {}
        if isinstance(ts, (int, float)):
            stamps.append(ts)
        if typ == "tool_use":
            st = part.get("state") or {}
            tm = st.get("time") or {}
            s, en = tm.get("start"), tm.get("end")
            inp = st.get("input") or {}
            name = part.get("tool", "?")
            tools.append({"tool": name, "start": s, "end": en, "status": st.get("status", "?"), "exit": exit_of(st),
                          "input": inp,
                          "cmd": inp.get("command") if isinstance(inp, dict) else None,
                          "path": next((inp.get(k) for k in ("path", "filePath", "file_path", "filename") if isinstance(inp, dict) and inp.get(k)), None)})
            if isinstance(s, (int, float)):
                stamps.append(s)
                points.append((s, f"{name} start"))
            if isinstance(en, (int, float)):
                stamps.append(en)
                points.append((en, f"{name} end"))
        elif "error" in str(typ).lower():
            errors.append(short(json.dumps({k: v for k, v in e.items() if k not in ("sessionID",)}), 300))
            if isinstance(ts, (int, float)):
                points.append((ts, typ))
        elif typ == "text":
            texts.append(part.get("text", ""))
            if isinstance(ts, (int, float)):
                points.append((ts, "text"))
        elif typ == "step_finish":
            finishes.append(part)
            if isinstance(ts, (int, float)):
                points.append((ts, "step_finish"))
        elif typ == "step_start" and isinstance(ts, (int, float)):
            points.append((ts, "step_start"))
        elif isinstance(ts, (int, float)):
            points.append((ts, typ))
    r = {"events": events, "raw": raw, "tools": tools, "texts": texts, "finishes": finishes, "errors": errors}
    if stamps:
        t0, t1 = min(stamps), max(stamps)
    else:
        t0 = t1 = 0
    r["wall"] = (t1 - t0) / 1000
    # time any tool was running: union of intervals
    iv = sorted((t["start"], t["end"]) for t in tools if isinstance(t["start"], (int, float)) and isinstance(t["end"], (int, float)))
    busy, cur_s, cur_e = 0, None, None
    for s, e in iv:
        if cur_e is None or s > cur_e:
            if cur_e is not None:
                busy += cur_e - cur_s
            cur_s, cur_e = s, e
        else:
            cur_e = max(cur_e, e)
    if cur_e is not None:
        busy += cur_e - cur_s
    r["busy"] = busy / 1000
    r["wait"] = max(0.0, r["wall"] - r["busy"])
    r["steps"] = len(finishes) or sum(1 for e in events if e.get("type") == "step_start")
    pts = sorted(points)
    gaps = []
    inside = [(s, e) for s, e in iv]
    for (a, la), (b, lb) in zip(pts, pts[1:]):
        if b - a < 5000:
            continue
        if any(s <= a and b <= e for s, e in inside):
            continue  # silence inside a running tool is the tool's time, not the model's
        gaps.append(((b - a) / 1000, la, lb))
    r["gaps"] = sorted(gaps, reverse=True)[:3]
    tok = {"input": 0, "output": 0, "reasoning": 0}
    for f in finishes:
        t = f.get("tokens") or {}
        for k in tok:
            v = t.get(k)
            tok[k] += v if isinstance(v, (int, float)) else 0
    r["tokens"] = tok
    r["failed"] = sum(1 for t in tools if t["status"] != "completed" or (t["exit"] not in (None, 0)))
    return r


def dur(t):
    if isinstance(t["start"], (int, float)) and isinstance(t["end"], (int, float)):
        return (t["end"] - t["start"]) / 1000
    return 0.0


def name_parts(p):
    m = re.match(r"^(\d{8}T\d{6}Z)-(.+?)-((?:senior|adversarial|spec|security|claude)[A-Za-z0-9-]*)\.jsonl$", Path(p).name)
    return m.groups() if m else (Path(p).stem, "-", "?")


def detail(path):
    r = analyze(path)
    stamp, task, agent = name_parts(path)
    print(f"run {Path(path).name}")
    if not r["events"]:
        print(f"no JSON events ({len(r['raw'])} plain lines): this run used the default output format or failed before starting")
        for l in r["raw"][:10]:
            print("  " + short(l, 140))
        return
    print(f"task {task}  agent {agent}  wall {r['wall']:.0f}s  = tools {r['busy']:.0f}s + model wait {r['wait']:.0f}s  steps {r['steps']}")
    tk = r["tokens"]
    print(f"tokens: in {tk['input']}  out {tk['output']}  reasoning {tk['reasoning']}")
    by = {}
    for t in r["tools"]:
        b = by.setdefault(t["tool"], [0, 0.0, 0])
        b[0] += 1
        b[1] += dur(t)
        b[2] += (t["status"] != "completed") or (t["exit"] not in (None, 0))
    print("tools: " + ", ".join(f"{n} x{c} {s:.0f}s" + (f" ({f} failed)" if f else "") for n, (c, s, f) in sorted(by.items(), key=lambda kv: -kv[1][1])) if by else "tools: none")
    shells = [t for t in r["tools"] if t["cmd"]]
    if shells:
        print("shell commands (in order):")
        counts = {}
        for t in shells:
            k = " ".join(str(t["cmd"]).split())
            counts[k] = counts.get(k, 0) + 1
        for t in shells[:12]:
            ex = "" if t["exit"] in (None, 0) else f"  exit {t['exit']}"
            print(f"  {dur(t):5.1f}s  {short(t['cmd'])}{ex}")
        if len(shells) > 12:
            print(f"  ... {len(shells) - 12} more")
        rep = [(c, k) for k, c in counts.items() if c > 1 and TEST_RE.search(k)]
        if rep:
            print("repeated test/build commands: " + "; ".join(f"{short(k, 60)} x{c}" for c, k in sorted(rep, reverse=True)))
    wrote = sorted({t["path"] for t in r["tools"] if t["tool"] in WRITE_TOOLS and t["path"]})
    read = {t["path"] for t in r["tools"] if t["tool"] == "read" and t["path"]}
    if wrote:
        print("wrote/edited: " + ", ".join(wrote[:10]) + (f" (+{len(wrote) - 10})" if len(wrote) > 10 else ""))
    if read:
        print(f"read {len(read)} files" + (": " + ", ".join(sorted(read)[:6]) + (" ..." if len(read) > 6 else "")))
    if r["gaps"]:
        print("longest silences: " + "; ".join(f"{g:.0f}s ({a} -> {b})" for g, a, b in r["gaps"]))
    if r["errors"]:
        print(f"{len(r['errors'])} error event(s): " + " | ".join(r["errors"][:3]))
    if r["raw"]:
        print(f"{len(r['raw'])} non-JSON line(s): " + " | ".join(short(l, 100) for l in r["raw"][:3]))
    if r["texts"]:
        print("last message: " + short(r["texts"][-1], 200))


def tail(path):
    r = analyze(path)
    if not r["events"]:
        lines = Path(path).read_text(errors="replace").splitlines()
        print("\n".join(lines[-30:]))
        return
    if r["errors"]:
        print("error event(s):")
        for l in r["errors"][:5]:
            print("  " + l)
    if r["raw"]:
        print("non-JSON output:")
        for l in r["raw"][:10]:
            print("  " + short(l, 160))
    if r["texts"]:
        print(r["texts"][-1].strip()[:1200])
    print(f"trace: wall {r['wall']:.0f}s (tools {r['busy']:.0f}s, model wait {r['wait']:.0f}s), {r['steps']} steps, "
          f"{len(r['tools'])} tool calls ({r['failed']} failed). Detail: scripts/oc-trace.sh {path}")


def runs():
    if not tracedir or not Path(tracedir).is_dir():
        print(f"oc-trace: no trace directory ({tracedir or 'not a git repo'}). Runs are traced by scripts/oc.sh unless OC_TRACE=0.")
        sys.exit(1)
    return sorted(Path(tracedir).glob("*.jsonl"))


def table(files):
    print(f"{'run':20} {'task':6} {'agent':22} {'wall':>6} {'tools':>6} {'wait':>6} {'steps':>5} {'calls':>5} {'fail':>4} {'out tok':>8}")
    for f in files:
        r = analyze(f)
        stamp, task, agent = name_parts(f)
        print(f"{stamp:20} {task:6} {agent:22} {r['wall']:5.0f}s {r['busy']:5.0f}s {r['wait']:5.0f}s {r['steps']:5} {len(r['tools']):5} {r['failed']:4} {r['tokens']['output']:8}")


a0 = args[0]
if a0 == "--tail":
    tail(args[1])
elif a0 == "list":
    files = runs()
    n = int(args[1]) if len(args) > 1 and args[1].isdigit() else 20
    table(files[-n:]) if files else print("no traces yet")
elif Path(a0).is_file():
    detail(a0)
else:
    agent = args[1] if len(args) > 1 else None
    match = [f for f in runs() if name_parts(f)[1] == a0 and (agent is None or name_parts(f)[2] == agent)]
    if not match:
        print(f"no traces for task {a0}" + (f" agent {agent}" if agent else ""))
        sys.exit(1)
    table(match)
    print()
    detail(match[-1])
PY
