#!/usr/bin/env bash
# scripts/plan-check.sh: design tier and assumption checks, and the Files warnings.
. "$(dirname "$0")/lib.sh"
C=openspec/changes/c1

t "default fixture has no errors; untidy Files line warns; glob does not"
run bash scripts/plan-check.sh $C
expect_rc 0
expect_out "0 errors"
expect_out "warn  1.3: Files has no paths in backticks"
expect_no "top-level .\\.snap"

t "missing TIER line warns and is treated as FULL"
design ""
run bash scripts/plan-check.sh $C
expect_rc 0
expect_out "no .TIER: LIGHT\\|FULL. line; treated as FULL"

t "malformed TIER line is an error"
design "light"
run bash scripts/plan-check.sh $C
expect_rc 1
expect_out "ERROR design.md: TIER line must be exactly"

t "Agent: claude in a LIGHT change warns; in a FULL change it does not"
sed -i 's/Agent: senior-dev/Agent: claude/' $C/tasks.md
run bash scripts/plan-check.sh $C
expect_out "Agent: claude in a TIER: LIGHT change"
design FULL
run bash scripts/plan-check.sh $C
expect_no "Agent: claude in a TIER: LIGHT change"

t "assumption with dependents and no Verify task is an error"
design LIGHT "- A1: add is pure. Settle with: \`grep -n add src/add.js\`. Depends: 1.1"
run bash scripts/plan-check.sh $C
expect_rc 1
expect_out "ERROR design.md: assumption A1 has dependents but no .Verify A1:. task"

t "Verify task present but dependent does not depend on it warns"
design LIGHT "- A1: add is pure. Settle with: \`grep -n add src/add.js\`. Depends: 1.3"
sed -i 's/- \[ \] 1.2 Read-only check/- [ ] 1.2 Verify A1: add is pure/' $C/tasks.md
run bash scripts/plan-check.sh $C
expect_rc 0
expect_out "warn  1.3: depends on assumption A1 but not on its verify task 1.2"
sed -i '/1.3 Untidy/,$ s/Depends on: 1.1/Depends on: 1.1, 1.2/' $C/tasks.md
run bash scripts/plan-check.sh $C
expect_no "depends on assumption A1"

t "assumption with Depends: none needs no task"
design LIGHT "- A1: nothing depends on this. Depends: none"
run bash scripts/plan-check.sh $C
expect_rc 0
expect_no "assumption A1"

t "assumptions inside an HTML comment are ignored"
design LIGHT "<!-- - A1: example. Depends: 1.1 -->"
run bash scripts/plan-check.sh $C
expect_rc 0

done_tests
