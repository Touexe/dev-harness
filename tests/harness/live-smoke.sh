#!/usr/bin/env bash
# Live smoke test: real OpenCode dispatches through scripts/oc.sh in a throwaway repo. Costs a few cheap-model calls.
# usage: tests/harness/live-smoke.sh            needs OC_DEV_MODEL, OC_REVIEW_MODEL, OC_DEV_MODEL_LIGHT, OC_REVIEW_MODEL_LIGHT
#
# Runs: (1) LIGHT senior-dev task, (2) LIGHT adversarial review of that commit, (3) FULL senior-dev task.
# Harness checks (FAIL): the model oc.sh picked for each tier, opencode exit 0, a valid fact file, the scenario test
# passes. Worker behaviour (WARN, not a harness bug): files changed outside the task's Files line.
# The throwaway repo is kept and its path printed, so you can read the logs and the diff.
set -uo pipefail
HARNESS="$(cd "$(dirname "$0")/../.." && pwd)"

for v in OC_DEV_MODEL OC_REVIEW_MODEL OC_DEV_MODEL_LIGHT OC_REVIEW_MODEL_LIGHT; do
  [ -n "${!v:-}" ] || { echo "live-smoke: $v is not set (see README, Configure models)"; exit 2; }
done
command -v opencode >/dev/null || { echo "live-smoke: opencode not on PATH"; exit 2; }
command -v node >/dev/null || { echo "live-smoke: node not on PATH (the sample task uses node --test)"; exit 2; }

R="$(mktemp -d)"
cd "$R" || exit 2
git init -q
git config user.email smoke@example.invalid
git config user.name smoke
git config core.autocrlf false
cp -r "$HARNESS/scripts" .
mkdir -p docs .opencode/agent src openspec/changes/c1/specs/calc
cp "$HARNESS/docs/facts.md" "$HARNESS/docs/fact.example.json" docs/
cp "$HARNESS"/.agents/skills/project-bootstrap/templates/opencode-agents/*.md .opencode/agent/
echo '{"name":"smoke","type":"module","scripts":{"test":"node --test"}}' > package.json
C=openspec/changes/c1
cat > $C/specs/calc/spec.md <<'EOF'
## ADDED Requirements

### Requirement: Add
The module src/calc.js SHALL export add(a, b) returning a + b.

#### Scenario: Adds two numbers
- **WHEN** add(1, 2) is called
- **THEN** it returns 3

### Requirement: Subtract
The module src/sub.js SHALL export sub(a, b) returning a - b.

#### Scenario: Subtracts two numbers
- **WHEN** sub(5, 3) is called
- **THEN** it returns 2
EOF
cat > $C/tasks.md <<'EOF'
## 1. Calc

- [ ] 1.1 Implement add
  - Agent: senior-dev
  - Spec: specs/calc/spec.md scenarios: "Adds two numbers"
  - Files: `src/calc.js`, `src/calc.test.js`
  - Context: ES module, named export `add`; test with node:test and node:assert/strict
  - Done when: `node --test src/calc.test.js` passes
  - Depends on: none
- [ ] 1.2 Implement sub
  - Agent: senior-dev
  - Spec: specs/calc/spec.md scenarios: "Subtracts two numbers"
  - Files: `src/sub.js`, `src/sub.test.js`
  - Context: ES module, named export `sub`; test with node:test and node:assert/strict
  - Done when: `node --test src/sub.test.js` passes
  - Depends on: none
EOF
tier() { printf '## Triage\n\nTIER: %s\n\n## Context\n\nNew pure functions, no existing code.\n\n## Assumptions\n\nNone\n' "$1" > $C/design.md; }
tier LIGHT
git add -A && git commit -qm "smoke fixture"

FAILS=0
WARNS=0
fail() { FAILS=$((FAILS + 1)); echo "FAIL $*"; }
warn() { WARNS=$((WARNS + 1)); echo "WARN $*"; }
pass() { echo "ok   $*"; }

prompt() { # task-id title file test scenario export
  cat <<EOF
Task $1 from the OpenSpec change at $C/ ($2).
Spec: $C/specs/calc/spec.md, scenario "$5".
Files you may create or change, and no others: $3, $4.
Context: ES module (package.json has "type": "module"), named export \`$6\`. Test with node:test and node:assert/strict.
Rules: red-green-refactor; do not touch any other file (do not edit tasks.md).
Done when: \`node --test $4\` passes.
Before you stop, write the fact file $C/facts/$1.json as described in docs/facts.md (see docs/fact.example.json).
EOF
}

dev_run() { # label task-id expected-model expected-tier file test scenario export
  local out code
  out="$(OC_TASK=$2 OC_CHANGE=$C bash scripts/oc.sh senior-dev "$(prompt "$2" "$1" "$5" "$6" "$7" "$8")" 2>&1)"
  code=$?
  printf '%s\n' "$out" | grep -E '^exit=' | sed 's/^/     /'
  printf '%s\n' "$out" | grep -qE "model=$3 tier=$4" && pass "$1: oc.sh picked $3 ($4)" || fail "$1: expected model=$3 tier=$4"
  case "$code" in
    0) pass "$1: dispatch exit 0, worker stayed in scope" ;;
    5) warn "$1: worker changed files outside its Files line:"; printf '%s\n' "$out" | grep 'OUT OF SCOPE' | sed 's/^/     /' ;;
    *) fail "$1: dispatch exit $code"; printf '%s\n' "$out" | tail -n 15 | sed 's/^/     | /' ;;
  esac
  if [ -f "$C/facts/$2.json" ] && bash scripts/facts.sh validate "$C/facts/$2.json" >/dev/null 2>&1; then
    pass "$1: fact file valid"
  else
    fail "$1: fact file $C/facts/$2.json missing or invalid"
  fi
  if node --test "$6" >/dev/null 2>&1; then pass "$1: node --test $6 passes"; else fail "$1: node --test $6 fails"; fi
  git add -A && git commit -qm "smoke: $1" >/dev/null
}

echo "== 1. LIGHT senior-dev"
dev_run "LIGHT add" 1.1 "$OC_DEV_MODEL_LIGHT" LIGHT src/calc.js src/calc.test.js "Adds two numbers" add

echo "== 2. LIGHT adversarial review of that commit"
out="$(OC_TASK=1.1 OC_CHANGE=$C bash scripts/oc.sh adversarial-reviewer \
  "Review the code diff for task 1.1 of $C: run \`git diff HEAD~1 HEAD\`. Label each finding BLOCKER or NOTE, or say no findings." 2>&1)"
code=$?
printf '%s\n' "$out" | grep -E '^exit=' | sed 's/^/     /'
printf '%s\n' "$out" | grep -qE "model=$OC_REVIEW_MODEL_LIGHT tier=LIGHT" && pass "review: oc.sh picked $OC_REVIEW_MODEL_LIGHT (LIGHT)" \
  || fail "review: expected model=$OC_REVIEW_MODEL_LIGHT tier=LIGHT"
[ "$code" -eq 0 ] && pass "review: exit 0" || fail "review: exit $code"
[ -z "$(git status --porcelain)" ] && pass "review: read-only (tree clean)" || warn "review: reviewer changed files: $(git status --short | tr '\n' ' ')"
git checkout -q -- . 2>/dev/null; git clean -fdq 2>/dev/null

echo "== 3. FULL senior-dev"
tier FULL
git add -A && git commit -qm "smoke: FULL" >/dev/null
dev_run "FULL sub" 1.2 "$OC_DEV_MODEL" FULL src/sub.js src/sub.test.js "Subtracts two numbers" sub

echo
bash scripts/dispatch-stats.sh | head -n 6
echo
echo "live-smoke: $FAILS failed, $WARNS warnings. Repo kept at $R (oc.sh logs are in /tmp/oc-*.log)"
[ "$FAILS" -eq 0 ]
