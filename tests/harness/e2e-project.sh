#!/usr/bin/env bash
# End-to-end test on a small real project: the harness pipeline after planning, with real OpenCode workers.
# usage: tests/harness/e2e-project.sh      needs OC_DEV_MODEL, OC_QA_MODEL, OC_REVIEW_MODEL (+ _LIGHT not needed: FULL tier)
# Costs a handful of cheap-model calls (2 senior-dev, 1 senior-qa, 1 adversarial-reviewer).
#
# Flow in a throwaway repo (kept, path printed):
#   plan-check -> dispatch 1.1 and 1.2 (senior-dev) -> dispatch 1.3 (senior-qa, depends on both) -> adversarial review
#   of the whole range -> gate.sh from a stack profile (and a seeded failure it must catch) -> dispatch-stats
#   -> openspec archive.
# FAIL = harness bug or pipeline broken. WARN = worker behaviour or optional step.
set -uo pipefail
HARNESS="$(cd "$(dirname "$0")/../.." && pwd)"

for v in OC_DEV_MODEL OC_QA_MODEL OC_REVIEW_MODEL; do
  [ -n "${!v:-}" ] || { echo "e2e: $v is not set (see README, Configure models)"; exit 2; }
done
for c in opencode node python3 openspec; do
  command -v "$c" >/dev/null || { echo "e2e: $c not on PATH"; exit 2; }
done

R="$(mktemp -d)"
cd "$R" || exit 2
git init -q
git config user.email e2e@example.invalid
git config user.name e2e
git config core.autocrlf false
cp -r "$HARNESS/scripts" .
cp -r "$HARNESS/openspec" .
mkdir -p docs .opencode/agent src .harness
cp "$HARNESS/docs/facts.md" "$HARNESS/docs/fact.example.json" docs/
cp "$HARNESS"/.agents/skills/project-bootstrap/templates/opencode-agents/*.md .opencode/agent/
echo '{"name":"e2e","type":"module","scripts":{"test":"node --test"}}' > package.json
printf 'node_modules/\n.harness/\n' > .gitignore
cat > .harness/stack.json <<'EOF'
{"name":"node-e2e","kind":"backend","fix":[],"gate":[{"name":"node test","cmd":"node --test","when":["package.json"]}]}
EOF

C=openspec/changes/c1
mkdir -p $C/specs/calc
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

### Requirement: Public entry
The module src/index.js SHALL re-export add and sub.

#### Scenario: Entry exposes both
- **WHEN** src/index.js is imported
- **THEN** add(2, 2) returns 4 and sub(2, 2) returns 0
EOF
cat > $C/proposal.md <<'EOF'
## Why

Small calculator module to exercise the harness end to end.

## What Changes

- add src/calc.js, src/sub.js, src/index.js
EOF
cat > $C/design.md <<'EOF'
## Triage

TIER: FULL

## Context

New pure functions, no existing code.

## Assumptions

None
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
- [ ] 1.3 Public entry with integration test
  - Agent: senior-qa
  - Spec: specs/calc/spec.md scenarios: "Entry exposes both"
  - Files: `src/index.js`, `src/index.test.js`
  - Context: ES module; index.js re-exports `add` from ./calc.js and `sub` from ./sub.js; test imports from ./index.js
  - Done when: `node --test src/index.test.js` passes
  - Depends on: 1.1, 1.2
EOF
git add -A && git commit -qm "e2e fixture"

FAILS=0
WARNS=0
fail() { FAILS=$((FAILS + 1)); echo "FAIL $*"; }
warn() { WARNS=$((WARNS + 1)); echo "WARN $*"; }
pass() { echo "ok   $*"; }

echo "== 1. plan-check"
if out="$(bash scripts/plan-check.sh $C 2>&1)"; then pass "plan-check clean"; else fail "plan-check"; printf '%s\n' "$out" | sed 's/^/     | /'; fi
printf '%s\n' "$out" | grep -E '^WARN' | sed 's/^/     /'

echo "== 2. openspec validate (optional)"
if out="$(openspec validate c1 2>&1)"; then pass "openspec validate"; else warn "openspec validate: $(printf '%s' "$out" | head -n 3 | tr '\n' ' ')"; fi

prompt() { # task-id title files test scenario extra
  cat <<EOF
Task $1 from the OpenSpec change at $C/ ($2).
Spec: $C/specs/calc/spec.md, scenario "$5".
Files you may create or change, and no others: $3.
Context: ES module (package.json has "type": "module"). Test with node:test and node:assert/strict. $6
Rules: red-green-refactor; do not touch any other file (do not edit tasks.md).
Done when: \`node --test $4\` passes.
Before you stop, write the fact file $C/facts/$1.json as described in docs/facts.md (see docs/fact.example.json).
EOF
}

run_task() { # agent task-id title files test scenario extra
  local out code
  out="$(OC_TASK=$2 OC_CHANGE=$C bash scripts/oc.sh "$1" "$(prompt "$2" "$3" "$4" "$5" "$6" "$7")" 2>&1)"
  code=$?
  printf '%s\n' "$out" | grep -E '^exit=' | sed 's/^/     /'
  case "$code" in
    0) pass "$2 ($1): exit 0, in scope" ;;
    5) warn "$2: out of scope:"; printf '%s\n' "$out" | grep 'OUT OF SCOPE' | sed 's/^/     /' ;;
    *) fail "$2 ($1): exit $code"; printf '%s\n' "$out" | tail -n 15 | sed 's/^/     | /' ;;
  esac
  if [ -f "$C/facts/$2.json" ] && bash scripts/facts.sh validate "$C/facts/$2.json" >/dev/null 2>&1; then
    pass "$2: fact file valid"
  else
    fail "$2: fact file missing or invalid"
  fi
  if node --test "$5" >/dev/null 2>&1; then pass "$2: node --test $5 passes"; else fail "$2: node --test $5 fails"; fi
  git add -A && git commit -qm "e2e: task $2" >/dev/null
}

echo "== 3. senior-dev 1.1, 1.2"
run_task senior-dev 1.1 "Implement add" "src/calc.js, src/calc.test.js" src/calc.test.js "Adds two numbers" "Named export \`add\`."
run_task senior-dev 1.2 "Implement sub" "src/sub.js, src/sub.test.js" src/sub.test.js "Subtracts two numbers" "Named export \`sub\`."

echo "== 4. senior-qa 1.3 (depends on 1.1, 1.2)"
run_task senior-qa 1.3 "Public entry" "src/index.js, src/index.test.js" src/index.test.js "Entry exposes both" \
  "index.js re-exports add from ./calc.js and sub from ./sub.js; the test imports from ./index.js."

echo "== 5. adversarial review of the whole change"
FIRST="$(git log --format=%H --grep='e2e fixture' -n 1)"
out="$(OC_CHANGE=$C OC_TASK=review bash scripts/oc.sh adversarial-reviewer \
  "Review the code for change $C: run \`git diff $FIRST HEAD -- src\`. Label each finding BLOCKER or NOTE, or say no findings." 2>&1)"
code=$?
printf '%s\n' "$out" | grep -E '^exit=' | sed 's/^/     /'
[ "$code" -eq 0 ] && pass "review: exit 0" || fail "review: exit $code"
[ -z "$(git status --porcelain)" ] && pass "review: read-only (tree clean)" || warn "review changed files: $(git status --short | tr '\n' ' ')"
git checkout -q -- . 2>/dev/null; git clean -fdq 2>/dev/null

echo "== 6. gate.sh"
if out="$(bash scripts/gate.sh 2>&1)"; then pass "gate passes on finished work"; else fail "gate failed on finished work"; printf '%s\n' "$out" | tail -n 12 | sed 's/^/     | /'; fi
cat > src/seeded.test.js <<'EOF'
import test from 'node:test';
import assert from 'node:assert/strict';
test('seeded failure', () => assert.equal(1, 2));
EOF
if bash scripts/gate.sh >/dev/null 2>&1; then fail "gate missed a seeded failing test"; else pass "gate catches a seeded failing test"; fi
rm -f src/seeded.test.js

echo "== 7. scope-check on a seeded stray file"
echo 'x' > src/stray.js
if bash scripts/scope-check.sh $C 1.1 >/dev/null 2>&1; then fail "scope-check missed src/stray.js"; else pass "scope-check flags src/stray.js for 1.1"; fi
rm -f src/stray.js

echo "== 8. dispatch-stats"
stats="$(bash scripts/dispatch-stats.sh 2>&1)"
printf '%s\n' "$stats" | head -n 8 | sed 's/^/     /'
n="$(printf '%s\n' "$stats" | grep -cE 'senior-dev|senior-qa|adversarial-reviewer')"
[ "$n" -ge 3 ] && pass "stats list the agents used" || warn "stats show $n agent rows"

echo "== 9. archive"
if out="$(HARNESS_ALLOW_ARCHIVE=1 openspec archive c1 -y 2>&1)"; then
  pass "openspec archive"
  [ -d openspec/specs/calc ] && pass "spec synced to openspec/specs/calc" || warn "no openspec/specs/calc after archive"
else
  warn "openspec archive: $(printf '%s' "$out" | head -n 3 | tr '\n' ' ')"
fi

echo
echo "e2e: $FAILS failed, $WARNS warnings. Repo kept at $R (oc.sh logs are in /tmp/oc-*.log)"
[ "$FAILS" -eq 0 ]
