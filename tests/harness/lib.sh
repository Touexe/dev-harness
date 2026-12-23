# Shared helpers for the harness script tests. Sourced by tests/harness/test_*.sh.
# Each test works in a fresh throwaway git repo with a copy of scripts/ and a fake `opencode` first on PATH,
# so no model is ever called and nothing outside the temp dir changes.
set -uo pipefail

HARNESS="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0
FAIL=0
OUT=""
RC=0
CURRENT=""

# Start a named test in a new repo: scripts/, a fake opencode, one committed change at openspec/changes/c1.
t() {
  CURRENT="$1"
  R="$(mktemp -d)"
  cd "$R" || exit 1
  git init -q
  git config user.email t@example.invalid
  git config user.name test
  git config core.autocrlf false
  cp -r "$HARNESS/scripts" .
  mkdir -p bin openspec/changes/c1/specs/calc src
  FAKE_ARGS="$(mktemp)"
  export FAKE_ARGS
  cat > bin/opencode <<'EOF'
#!/usr/bin/env bash
# Fake opencode: records its arguments, touches $FAKE_WRITES, writes $FAKE_FACT (valid unless FAKE_BAD_FACT=1).
printf '%s\n' "$*" > "$FAKE_ARGS"
[ -n "${FAKE_EVENTS:-}" ] && cat "$FAKE_EVENTS"
[ -n "${FAKE_SLEEP:-}" ] && sleep "$FAKE_SLEEP"
for f in ${FAKE_WRITES:-}; do mkdir -p "$(dirname "$f")"; echo changed >> "$f"; done
if [ -n "${FAKE_FACT:-}" ]; then
  mkdir -p "$(dirname "$FAKE_FACT")"
  id="$(basename "$FAKE_FACT" .json)"
  if [ "${FAKE_BAD_FACT:-0}" = 1 ]; then
    echo '{"task_id": "'"$id"'"}' > "$FAKE_FACT"
  else
    printf '{"task_id":"%s","summary":"s","detail":"d","evidence":"ok","confidence":"observed","source":"test_output","outcome":"positive"}\n' "$id" > "$FAKE_FACT"
  fi
fi
exit "${FAKE_EXIT:-0}"
EOF
  chmod +x bin/opencode
  PATH="$R/bin:$PATH"
  export PATH
  # Keep the caller's real model settings out of the tests.
  unset OC_DEV_MODEL OC_QA_MODEL OC_REVIEW_MODEL OC_DEV_MODEL_LIGHT OC_QA_MODEL_LIGHT OC_REVIEW_MODEL_LIGHT \
        OC_TASK OC_CHANGE OC_ALLOW_DIRTY OC_TRACE OC_TRACE_DIR OC_TRACE_KEEP FAKE_EVENTS FAKE_WRITES FAKE_FACT FAKE_EXIT FAKE_BAD_FACT 2>/dev/null || true
  cat > openspec/changes/c1/specs/calc/spec.md <<'EOF'
## ADDED Requirements

### Requirement: Add
The system SHALL add two numbers.

#### Scenario: Adds two numbers
- **WHEN** add(1, 2)
- **THEN** it returns 3
EOF
  echo "export const add = () => 0;" > src/add.js
  design LIGHT
  tasks_default
  commit init
}

commit() { git add -A >/dev/null 2>&1; git commit -qm "${1:-x}" >/dev/null 2>&1; }

# design <TIER line value or ""> [assumptions body]
design() {
  {
    echo "## Triage"
    echo
    [ -n "$1" ] && echo "TIER: $1"
    echo
    echo "## Context"
    echo
    echo "add lives in src/add.js:1."
    echo
    echo "## Assumptions"
    echo
    echo "${2:-None}"
  } > openspec/changes/c1/design.md
}

tasks_default() {
  cat > openspec/changes/c1/tasks.md <<'EOF'
## 1. Add

- [ ] 1.1 Implement add
  - Agent: senior-dev
  - Spec: specs/calc/spec.md scenarios: "Adds two numbers"
  - Files: `src/add.js`, `src/add.test.js`, `src/fixtures/`,
    `src/*.snap`
  - Context: pure function
  - Done when: `git --version` passes
  - Depends on: none
- [ ] 1.2 Read-only check
  - Agent: senior-dev
  - Spec: n/a (assumption A1)
  - Files: none
  - Context: x
  - Done when: run `git --version`
  - Depends on: none
- [ ] 1.3 Untidy files line
  - Agent: senior-dev
  - Spec: specs/calc/spec.md scenarios: "Adds two numbers"
  - Files: src/other.js (new), src/b.js
  - Context: x
  - Done when: `git --version` passes
  - Depends on: 1.1
EOF
}

# run <cmd...>: capture combined output in $OUT and the exit code in $RC.
run() { OUT="$("$@" 2>&1)"; RC=$?; }

ok()   { PASS=$((PASS + 1)); }
bad()  { FAIL=$((FAIL + 1)); printf 'FAIL %s: %s\n' "$CURRENT" "$1"; printf '%s\n' "$OUT" | sed 's/^/    | /' | head -n 25; }

expect_rc()   { if [ "$RC" -eq "$1" ]; then ok; else bad "exit $RC, want $1"; fi; }
expect_out()  { if printf '%s\n' "$OUT" | grep -qE -- "$1"; then ok; else bad "output lacks /$1/"; fi; }
expect_no()   { if printf '%s\n' "$OUT" | grep -qE -- "$1"; then bad "output has /$1/"; else ok; fi; }
expect_args() { if grep -qE -- "$1" "$FAKE_ARGS"; then ok; else bad "opencode args lack /$1/ (got: $(cat "$FAKE_ARGS"))"; fi; }
expect_file() { if [ -e "$1" ]; then ok; else bad "missing file $1"; fi; }

done_tests() {
  cd "$HARNESS" || true
  printf '%s: %d passed, %d failed\n' "$(basename "$0")" "$PASS" "$FAIL"
  [ "$FAIL" -eq 0 ]
}
