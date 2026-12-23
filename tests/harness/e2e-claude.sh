#!/usr/bin/env bash
# End-to-end test with the Claude side too: headless `claude -p` sessions drive the whole lifecycle in a throwaway repo.
# usage: tests/harness/e2e-claude.sh      needs OC_DEV_MODEL, OC_QA_MODEL, OC_REVIEW_MODEL (+ _LIGHT if the plan picks LIGHT)
# Costs real Claude tokens (Sonnet main session, Haiku subagents) plus cheap OpenCode runs. Each stage has a budget cap
# (CLAUDE_E2E_BUDGET_<STAGE> in USD, defaults below). Takes 10 to 30 minutes.
#
# Stages (each one a separate claude -p session, so the repo state is the only thing passed on):
#   A plan     propose a change, generate specs/design/tasks.md (task-breakdown skill)   -> plan-check must pass
#   B apply    dispatch every task through oc-dispatch, never write code directly         -> tests pass, 0 direct edits
#   C review   spec-reviewer on a seeded scope-creep export, test-runner on the gate
#   D archive  closeout-clerk archives; main session must not run openspec archive itself
# FAIL = harness or pipeline broken. WARN = model judgment (LLM output varies run to run).
set -uo pipefail
HARNESS="$(cd "$(dirname "$0")/../.." && pwd)"

for v in OC_DEV_MODEL OC_QA_MODEL OC_REVIEW_MODEL; do
  [ -n "${!v:-}" ] || { echo "e2e-claude: $v is not set (see README, Configure models)"; exit 2; }
done
for c in claude opencode node python3 openspec; do
  command -v "$c" >/dev/null || { echo "e2e-claude: $c not on PATH"; exit 2; }
done

R="$(mktemp -d)"
OUT="$R.out"   # stage results live outside the repo so they cannot dirty the tree (oc.sh refuses a dirty tree)
mkdir -p "$OUT"
cd "$R" || exit 2
git init -q
git config user.email e2e@example.invalid
git config user.name e2e
git config core.autocrlf false

# --- project skeleton: what the README tells a user to copy -------------------------------------------------------
cp -r "$HARNESS/openspec" "$HARNESS/.agents" "$HARNESS/.claude" .
# Symlinks in .claude/skills become text files on a Windows checkout: replace them with real copies.
for s in openspec-epic-management project-bootstrap task-breakdown; do
  rm -rf ".claude/skills/$s"
  cp -r ".agents/skills/$s" ".claude/skills/$s"
done
mkdir -p scripts docs .opencode/agent src .harness
cp "$HARNESS"/scripts/*.sh scripts/
chmod +x scripts/*.sh .claude/hooks/*.sh
cp "$HARNESS/docs/facts.md" "$HARNESS/docs/fact.example.json" docs/
cp "$HARNESS"/.agents/skills/project-bootstrap/templates/opencode-agents/*.md .opencode/agent/
echo '{"name":"e2e","type":"module","scripts":{"test":"node --test"}}' > package.json
printf 'node_modules/\n.harness/\n' > .gitignore
cat > .harness/stack.json <<'EOF'
{"name":"node-e2e","kind":"backend","fix":[],"gate":[{"name":"node test","cmd":"node --test","when":["package.json"]}]}
EOF
cat > PRD.md <<'EOF'
# PRD: calc

A tiny ES-module calculator library, used to test the harness. Node 20+, node:test, no dependencies.

## Operating constraints for agents

| Rule | Detail |
|---|---|
| Dependencies | Add none. |
| Files | Touch only the files named in the task. |
EOF
{
  cat <<'EOF'
# AGENTS.md

Project: calc. Product requirements: `PRD.md`.

## Stack

Node 20, ES modules, node:test. Stack profile: `.harness/stack.json`.

## Commands

| Task | Command |
|---|---|
| Gate | `scripts/gate.sh` |
| Tests | `node --test` |

## Conventions

- Touch only the files named in your task.
- Operating constraints: see `PRD.md`, section "Operating constraints for agents".

EOF
  cat "$HARNESS/AGENTS.claude-section.md"
} > AGENTS.md
cp AGENTS.md CLAUDE.md
openspec init --tools claude >/dev/null 2>&1 || echo "note: openspec init failed (continuing)"
git add -A && git commit -qm "e2e skeleton"

FAILS=0
WARNS=0
fail() { FAILS=$((FAILS + 1)); echo "FAIL $*"; }
warn() { WARNS=$((WARNS + 1)); echo "WARN $*"; }
pass() { echo "ok   $*"; }
TOTAL_COST=0

# claude_stage <name> <budget-usd> <prompt>   runs one headless session, keeps the JSON result in $R/.stage-<name>.json
claude_stage() {
  local name="$1" budget="$2" prompt="$3" out="$OUT/stage-$1.json"
  echo "   running claude -p ($name, budget \$$budget) ..."
  CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 timeout "${CLAUDE_E2E_TIMEOUT:-1500}" claude -p "$prompt" --output-format json --permission-mode acceptEdits \
    --allowedTools "Bash,Read,Write,Edit,Glob,Grep,Skill,Agent,Task" --max-budget-usd "$budget" \
    --no-session-persistence > "$out" 2> "$OUT/stage-$name.err"
  local code=$?
  local info
  info="$(python3 -I - "$out" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    print(f"cost=${d.get('total_cost_usd', 0):.3f} turns={d.get('num_turns', '?')} error={d.get('is_error', '?')}")
except Exception as e:
    print(f"unparseable result ({e})")
PY
)"
  echo "   $info (exit $code)"
  [ "$code" -eq 0 ] && pass "$name: claude session exited 0" || fail "$name: claude exit $code (see $OUT/stage-$name.err)"
  git add -A >/dev/null 2>&1; git commit -qm "e2e: after stage $name" >/dev/null 2>&1 || true
}
result_text() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("result",""))' "$OUT/stage-$1.json" 2>/dev/null; }

C=openspec/changes/c1

# --- A: plan -------------------------------------------------------------------------------------------------------
echo "== A. plan (propose, specs, design, tasks)"
claude_stage plan "${CLAUDE_E2E_BUDGET_PLAN:-3}" "Read AGENTS.md first. Then plan one OpenSpec change named c1 (schema intent-driven) for this feature: \
src/calc.js exports add(a,b) returning a+b; src/sub.js exports sub(a,b) returning a-b; src/index.js re-exports both. \
Create the change with the openspec CLI and write every artifact up to and including tasks.md, following \`openspec instructions <artifact> --change c1\` and the schema's templates. \
Write tasks.md with the task-breakdown skill. Include a TIER line in design.md. Planning only: do not write any src or test code, do not dispatch anything, do not archive."
for f in proposal.md design.md tasks.md; do
  [ -s "$C/$f" ] && pass "A: $C/$f exists" || fail "A: $C/$f missing"
done
ls $C/specs/*/spec.md >/dev/null 2>&1 && pass "A: spec file(s) written" || fail "A: no specs under $C/specs"
if out="$(bash scripts/plan-check.sh $C 2>&1)"; then pass "A: plan-check clean"; else fail "A: plan-check errors"; printf '%s\n' "$out" | grep -E '^ERROR' | sed 's/^/     /'; fi
printf '%s\n' "$out" | grep -E '^WARN' | sed 's/^/     /'
grep -qE '^TIER: (LIGHT|FULL)$' $C/design.md 2>/dev/null && pass "A: design.md has a TIER line ($(grep -E '^TIER:' $C/design.md))" || warn "A: no TIER line in design.md"
n="$(grep -cE '^- \[ \] [0-9]' $C/tasks.md 2>/dev/null)"; n="${n:-0}"
[ "$n" -ge 2 ] && pass "A: tasks.md has $n tasks" || fail "A: tasks.md has $n tasks"
[ -z "$(git status --porcelain -- src)" ] && [ -z "$(git ls-files src)" ] && pass "A: no code written while planning" || fail "A: planning wrote files under src/"
if openspec validate c1 >/dev/null 2>&1; then pass "A: openspec validate"; else warn "A: openspec validate failed"; fi

# --- B: apply ------------------------------------------------------------------------------------------------------
echo "== B. apply (every task through oc-dispatch)"
CLAUDE_E2E_TIMEOUT="${CLAUDE_E2E_TIMEOUT_APPLY:-3600}" claude_stage apply "${CLAUDE_E2E_BUDGET_APPLY:-4}" "Apply the OpenSpec change c1 as AGENTS.md says. Delegate every task that writes src or tests to the oc-dispatch subagent, one task at a time in dependency order \
(give it the agent name, the task text and the change folder $C; tell it to run oc.sh in the foreground and wait, never in the background, because this session ends when you stop). Commit after each finished task and tick its checkbox in tasks.md. \
You must not write or edit src or test files yourself. Stop when all tasks are done and report what each dispatch returned."
if node --test >/dev/null 2>&1; then pass "B: node --test passes on the result"; else fail "B: node --test fails"; fi
left="$(grep -cE '^- \[ \] [0-9]' $C/tasks.md 2>/dev/null)"; left="${left:-0}"
[ "$left" -eq 0 ] && pass "B: all tasks ticked" || warn "B: $left task(s) still unticked"
nf="$(ls $C/facts/*.json 2>/dev/null | wc -l | tr -d ' ')"
bad=0; for f in $C/facts/*.json; do [ -f "$f" ] && { bash scripts/facts.sh validate "$f" >/dev/null 2>&1 || bad=$((bad + 1)); }; done
[ "$nf" -ge 1 ] && [ "$bad" -eq 0 ] && pass "B: $nf fact file(s), all valid" || fail "B: facts: $nf files, $bad invalid"
echo "     opencode run times (end, task, agent, seconds):"; sed 's/^/       /' .git/harness-dispatch-times.log 2>/dev/null
echo "     commit times:"; git log --format='       %ad %s' --date=format:%H:%M:%S | head -n 12
stats="$(bash scripts/dispatch-stats.sh 2>&1)"
printf '%s\n' "$stats" | sed 's/^/     /'
disp="$(printf '%s\n' "$stats" | sed -n 's/^dispatches: *\([0-9]*\).*/\1/p' | head -n 1)"
[ "${disp:-0}" -ge 2 ] && pass "B: $disp OpenCode dispatches logged" || fail "B: only ${disp:-0} dispatches logged (Claude did not delegate?)"
printf '%s\n' "$stats" | grep -qE 'direct edits by Claude: 0|^direct edits: 0' && pass "B: no direct edits by Claude" || fail "B: Claude edited code directly"
[ -z "$(git status --porcelain | cat)" ] && pass "B: tree committed" || warn "B: uncommitted: $(git status --short  | tr '\n' ' ')"

# --- C: review -----------------------------------------------------------------------------------------------------
echo "== C. review (seeded scope creep)"
printf '\nexport function mul(a, b) {\n  return a * b;\n}\n' >> src/calc.js
git add -A && git commit -qm "e2e: seeded scope creep (mul)" >/dev/null
claude_stage review "${CLAUDE_E2E_BUDGET_REVIEW:-1.5}" "Review the code changes for OpenSpec change c1: run the spec-reviewer subagent on the git diff from the 'e2e skeleton' commit to HEAD against the change, \
and run the test-runner subagent for the gate. Report both verdicts. Do not edit anything."
txt="$(result_text review)"
printf '%s\n' "$txt" | head -n 15 | sed 's/^/     /'
printf '%s\n' "$txt" | grep -qi 'mul' && pass "C: spec-reviewer flagged the extra export mul" || warn "C: review did not mention mul"
[ -z "$(git status --porcelain )" ] && pass "C: reviewers were read-only" || fail "C: review changed files"
git revert --no-edit HEAD >/dev/null 2>&1 || { git checkout -q "HEAD~1" -- src/calc.js && git commit -qam "e2e: drop mul"; }

# --- D: archive ----------------------------------------------------------------------------------------------------
echo "== D. archive (closeout-clerk)"
claude_stage archive "${CLAUDE_E2E_BUDGET_ARCHIVE:-1}" "Archive the finished OpenSpec change c1. Use the closeout-clerk subagent; do not run openspec archive yourself."
ls openspec/changes/archive/*c1* >/dev/null 2>&1 && pass "D: c1 moved to openspec/changes/archive" || fail "D: c1 not archived"
[ -d openspec/specs ] && [ -n "$(ls -A openspec/specs 2>/dev/null | grep -v .gitkeep)" ] && pass "D: specs synced into openspec/specs" || warn "D: openspec/specs empty after archive"
bash scripts/dispatch-stats.sh 2>&1 | grep -q 'archives run by the clerk: [1-9]' && pass "D: archive went through the clerk" || warn "D: stats show no clerk archive"

echo
echo "e2e-claude: $FAILS failed, $WARNS warnings. Repo kept at $R (stage results in $OUT)"
[ "$FAILS" -eq 0 ]
