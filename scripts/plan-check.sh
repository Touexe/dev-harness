#!/usr/bin/env bash
# Mechanical pre-apply check of a change's tasks.md. Costs no model tokens.
# usage: scripts/plan-check.sh <change-dir>      e.g. openspec/changes/e1-s3
# exit 0 = nothing blocking (warnings may print), 1 = at least one ERROR.
#
# ERROR (fix before apply): a task line is missing a required field; Depends on names a task that does not exist;
#   a Spec scenario name is not found in the change's specs; a Done when command cannot run (program not found,
#   or a `pnpm|npm|yarn ... <script>` whose package has no such script); design.md has a malformed TIER line;
#   a design.md assumption with dependents has no `Verify A<n>:` task.
# WARN (look at it): wording that hands a decision to the implementer; no Done when tests; Files names that do not
#   exist and are not under a directory that exists; Files with no backticked paths; no TIER line; Agent: claude in a
#   LIGHT change; a task that depends on an assumption but not on its verify task.
# It never runs a task's tests (they are meant to fail before the work). It only checks the commands could run.
set -uo pipefail

CHANGE="${1:-}"
[ -n "$CHANGE" ] && [ -f "$CHANGE/tasks.md" ] || { echo "usage: scripts/plan-check.sh <change-dir> (needs tasks.md)"; exit 2; }
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT" || exit 2

exec python3 -I - "$CHANGE" "$ROOT" <<'PY'
import glob, json, os, re, shlex, shutil, sys
from pathlib import Path

change, root = Path(sys.argv[1]), sys.argv[2]
text = (change / "tasks.md").read_text()
spec_text = "\n".join(p.read_text() for p in change.glob("specs/**/*") if p.is_file())
path = os.pathsep.join([os.path.join(root, ".venv", "bin"), os.path.join(root, "node_modules", ".bin"), os.environ.get("PATH", "")])

tasks, cur = {}, None
for line in text.splitlines():
    m = re.match(r"^- \[[ xX]\]\s+(\d+(?:\.\d+)*)\b\s*(.*)", line)
    if m:
        cur = {"id": m.group(1), "title": m.group(2), "fields": {}}
        tasks[cur["id"]] = cur
        continue
    if cur is not None:
        f = re.match(r"^\s+(?:[-*]\s+)?(Agent|Spec|Files|Context|Done when|Depends on)\s*:\s*(.*)", line)
        if f:
            cur["fields"][f.group(1)] = f.group(2).strip()
            cur["last"] = f.group(1)
        elif line.strip() and line.startswith(" ") and cur.get("last"):
            cur["fields"][cur["last"]] += " " + line.strip()

errors, warns = [], []
strict_done = []
E = lambda t, msg: errors.append(f"ERROR {t['id']}: {msg}")
W = lambda t, msg: warns.append(f"warn  {t['id']}: {msg}")

def pkg_scripts(pkg_filter):
    """Find package.json files whose name matches a pnpm --filter value; return their scripts (or None)."""
    for pj in glob.glob("**/package.json", recursive=True):
        if "node_modules" in pj:
            continue
        try:
            d = json.loads(Path(pj).read_text())
        except Exception:
            continue
        if d.get("name") == pkg_filter or str(Path(pj).parent) == pkg_filter.lstrip("./"):
            return d.get("scripts", {}), pj
    return None, None

def check_command(t, cmd):
    try:
        argv = shlex.split(cmd)
    except ValueError:
        return
    while argv and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", argv[0]):
        argv = argv[1:]
    if not argv:
        return
    prog = argv[0]
    if prog in ("cd",) or prog.startswith(("./", "../", "/")) and os.path.exists(prog):
        return
    if shutil.which(prog, path=path) is None and not os.path.exists(prog):
        E(t, f"Done when command `{cmd}`: `{prog}` not found on PATH or in node_modules/.bin")
        return
    if prog in ("pnpm", "npm", "yarn"):
        rest = [a for a in argv[1:] if a not in ("run", "-r")]
        pkg = None
        for i, a in enumerate(rest):
            if a in ("--filter", "-F") and i + 1 < len(rest):
                pkg = rest[i + 1]
            elif a.startswith("--filter="):
                pkg = a.split("=", 1)[1]
        words = [a for a in rest if not a.startswith("-") and a != pkg]
        script = words[0] if words else None
        builtin = {"install", "i", "add", "exec", "dlx", "x", "test", "t", "start", "build", "lint", "typecheck", "dev"}
        if script and (pkg or script not in builtin or script in ("test", "build", "lint", "typecheck")):
            if pkg:
                scripts, where = pkg_scripts(pkg)
                if scripts is None:
                    E(t, f"Done when command `{cmd}`: no package named `{pkg}` found")
                elif script not in scripts and script not in ("exec", "dlx", "install", "add"):
                    E(t, f"Done when command `{cmd}`: {where} has no `{script}` script")
            elif Path("package.json").exists():
                scripts = json.loads(Path("package.json").read_text()).get("scripts", {})
                if script not in scripts and script not in ("exec", "dlx", "install", "add", "i", "x"):
                    E(t, f"Done when command `{cmd}`: root package.json has no `{script}` script")

DECIDE = re.compile(r"\b(choose|decide|pick (?:a|an|the)|your choice|invent|come up with|any suitable|appropriate (?:name|message|string|value)s?|e\.g\.,? (?:a|an) (?:name|message|string))\b", re.I)

for tid, t in tasks.items():
    f = t["fields"]
    for req in ("Agent", "Spec", "Files", "Context", "Done when", "Depends on"):
        if req not in f:
            E(t, f"missing `{req}` line")
    for dep in re.findall(r"\b\d+(?:\.\d+)+\b", f.get("Depends on", "")):
        if dep not in tasks:
            E(t, f"Depends on {dep}, which is not a task in tasks.md")
        elif dep == tid:
            E(t, "depends on itself")
    for name in re.findall(r'"([^"]{4,})"', f.get("Spec", "")):
        if spec_text and name.lower() not in spec_text.lower():
            E(t, f'Spec scenario "{name}" not found in {change}/specs')
    dw = f.get("Done when", "")
    openspec_bin = shutil.which("openspec")  # full path: on Windows the npm shim is openspec.cmd, which a bare name cannot launch
    if "--strict" in dw and openspec_bin and not strict_done:
        strict_done.append(1)
        import subprocess
        r = subprocess.run([openspec_bin, "validate", change.name, "--type", "change", "--strict"], capture_output=True, text=True)
        if r.returncode != 0:
            E(t, f"Done when uses --strict but `openspec validate {change.name} --strict` already fails now: " + (r.stdout + r.stderr).strip().splitlines()[-1][:160] if (r.stdout + r.stderr).strip() else "fails")
    for cmd in re.findall(r"`([^`]+)`", dw):
        if " " in cmd.strip() or "/" in cmd:
            check_command(t, cmd.strip())
    if "Done when" in f and not re.search(r"`[^`]+`", dw) and f.get("Agent", "").lower() != "claude":
        W(t, "Done when names no command in backticks, so the implementer has no pass-or-fail check")
    for p in re.findall(r"[\w./@*?-]+\.[A-Za-z0-9]{1,6}\b", f.get("Files", "")):
        if any(c in p for c in "*?"):
            continue
        top = Path(p).parts[0] if Path(p).parts else ""
        if top and not Path(p).is_absolute() and not Path(top).exists():
            W(t, f"Files: `{p}`: top-level `{top}` does not exist (typo, or a new package that an earlier task creates?)")
    for field in ("Context", "Done when", "Files"):
        m = DECIDE.search(f.get(field, "")) or (DECIDE.search(t["title"]) if field == "Context" else None)
        if m:
            W(t, f"`{m.group(0)}` in {field}: this may leave a decision or invented content to the implementer")

    files_line = f.get("Files", "")
    if "Files" in f and not re.search(r"`[^`]+`", files_line) and not re.match(r"^\s*none\b", files_line, re.I):
        W(t, "Files has no paths in backticks: scope-check guesses from the text, and may flag the worker's own files")

if not tasks:
    errors.append("ERROR: no tasks found (expected lines like `- [ ] 1.1 Title`)")

# Design tier and assumptions (see the intent-driven design instruction).
design = change / "design.md"
if design.exists():
    dtext = design.read_text()
    tiers = re.findall(r"^TIER:\s*(\S+)\s*$", dtext, re.M)
    if not tiers:
        warns.append("warn  design.md: no `TIER: LIGHT|FULL` line; treated as FULL (default worker model, full design)")
    elif tiers[0] not in ("LIGHT", "FULL") or len(set(tiers)) > 1:
        errors.append(f"ERROR design.md: TIER line must be exactly `TIER: LIGHT` or `TIER: FULL`, found {sorted(set(tiers))}")
    elif tiers[0] == "LIGHT":
        for tid, t in tasks.items():
            if t["fields"].get("Agent", "").strip().lower() == "claude":
                W(t, "Agent: claude in a TIER: LIGHT change: a new contract or type means T4 applies; re-triage to FULL?")
    sec = re.search(r"^## Assumptions\s*$(.*?)(?=^## |\Z)", dtext, re.M | re.S)
    if sec:
        body = re.sub(r"<!--.*?-->", "", sec.group(1), flags=re.S)
        for m in re.finditer(r"^\s*[-*]?\s*\**(A\d+)\b.*$", body, re.M):
            aid, line = m.group(1), m.group(0)
            dep = re.search(r"Depends?\s*(?:on)?\s*:\s*(.*)$", line, re.I)
            if dep and re.match(r"^\s*none\b", dep.group(1), re.I):
                continue
            verify = [t for t in tasks.values() if re.search(rf"\bVerify\s+{aid}\b", t["title"])]
            if not verify:
                errors.append(f"ERROR design.md: assumption {aid} has dependents but no `Verify {aid}:` task")
                continue
            vid = verify[0]["id"]
            for tid in re.findall(r"\bT?(\d+(?:\.\d+)+)\b", dep.group(1) if dep else ""):
                if tid in tasks and vid not in tasks[tid]["fields"].get("Depends on", ""):
                    W(tasks[tid], f"depends on assumption {aid} but not on its verify task {vid}")

for line in errors + warns:
    print(line)
print(f"plan-check: {len(tasks)} tasks, {len(errors)} errors, {len(warns)} warnings")
sys.exit(1 if errors else 0)
PY
