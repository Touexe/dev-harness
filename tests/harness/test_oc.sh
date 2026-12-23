#!/usr/bin/env bash
# scripts/oc.sh: model choice by tier, the reviewer guard, the scope check and exit codes. Uses the fake opencode.
. "$(dirname "$0")/lib.sh"
C=openspec/changes/c1
G=opencode-go/glm-5.3-flash
D=opencode-go/deepseek-v4.1-flash
models() { export OC_DEV_MODEL=$G OC_QA_MODEL=$D OC_REVIEW_MODEL=$D OC_DEV_MODEL_LIGHT=$D OC_REVIEW_MODEL_LIGHT=$G; }

t "FULL change: senior-dev gets OC_DEV_MODEL, reviewer gets OC_REVIEW_MODEL"
models; design FULL; commit full
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_rc 0
expect_out "model=$G tier=FULL"
expect_args "-m $G"
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh adversarial-reviewer "review"
expect_rc 0
expect_out "model=$D tier=FULL"

t "LIGHT change: models swap"
models
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_out "model=$D tier=LIGHT"
expect_args "-m $D"
OC_TASK=1.1 OC_CHANGE=$C/ run bash scripts/oc.sh adversarial-reviewer "review"
expect_out "model=$G tier=LIGHT"

t "LIGHT change without _LIGHT vars falls back to the normal models"
export OC_DEV_MODEL=$G OC_REVIEW_MODEL=$D
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_out "model=$G tier=LIGHT"

t "reviewer that resolves to the author's model is refused before opencode runs"
models; unset OC_REVIEW_MODEL_LIGHT
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh adversarial-reviewer "review"
expect_rc 6
expect_out "Set OC_REVIEW_MODEL_LIGHT"
if [ -s "$FAKE_ARGS" ]; then bad "opencode ran"; else ok; fi

t "explicit model argument wins over the tier"
models
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task" some/other-model
expect_out "model=some/other-model"
expect_args "-m some/other-model"

t "no OC_CHANGE means FULL"
models
OC_TASK=1.1 run bash scripts/oc.sh senior-dev "task"
expect_out "model=$G tier=FULL"

t "worker stays in scope: exit 0, log line has 8 columns with scope 0"
models
FAKE_WRITES="src/add.js src/add.test.js" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 0
expect_no "OUT OF SCOPE"
line="$(tail -n 1 .git/harness-dispatch.log)"
if [ "$(printf '%s' "$line" | awk -F'\t' '{print NF}')" = 8 ] && [ "${line##*$'\t'}" = 0 ]; then ok; else bad "log line: $line"; fi

t "worker writes outside its Files line: exit 5, files listed, nothing reverted"
models
FAKE_WRITES="src/add.js stray.txt" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 5
expect_out "OUT OF SCOPE 1.1: stray.txt"
expect_file stray.txt
line="$(tail -n 1 .git/harness-dispatch.log)"
if [ "${line##*$'\t'}" = 1 ]; then ok; else bad "scope column not 1: $line"; fi

t "after exit 5 the planner removes the stray file and re-dispatches the same task: allowed on the dirty tree"
models
FAKE_WRITES="src/add.js stray.txt" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 5
rm -f stray.txt
FAKE_WRITES="src/add.js" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task again"
expect_rc 0
expect_out "continuing fix round"
expect_no "refused"

t "a different task is still refused on the dirty tree after exit 5"
models
FAKE_WRITES="src/add.js stray.txt" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 5
OC_TASK=1.2 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "other task"
expect_rc 3

t "worker ticks tasks.md: out of scope"
models
FAKE_WRITES="$C/tasks.md" OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_rc 5
expect_out "OUT OF SCOPE 1.1: $C/tasks.md"

t "reviewer runs are not scope checked"
models
FAKE_WRITES="stray.txt" OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh adversarial-reviewer "review"
expect_rc 0
expect_no "OUT OF SCOPE"

t "agent's own failure wins over scope"
models
FAKE_EXIT=2 FAKE_WRITES="stray.txt" OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_rc 2

t "stalled run is cut off at OC_TIMEOUT: exit 124, logged"
models
FAKE_SLEEP=20 OC_TIMEOUT=1 OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_rc 124
expect_out "stalled"
if [ "$(cut -f5 .git/harness-dispatch.log 2>/dev/null | tail -n 1)" = 124 ]; then ok "stall is in the dispatch log"; else bad "stall is in the dispatch log"; fi

t "OC_TIMEOUT=0 turns the watchdog off"
models
FAKE_SLEEP=2 OC_TIMEOUT=0 OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_rc 0

t "invalid fact file: exit 4"
models
FAKE_BAD_FACT=1 FAKE_FACT=$C/facts/1.1.json FAKE_WRITES="src/add.js" OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 4

t "dirty tree: exit 3 and opencode is not called"
models
echo dirty >> src/add.js
OC_TASK=1.1 OC_CHANGE=$C run bash scripts/oc.sh senior-dev "task"
expect_rc 3
if [ -s "$FAKE_ARGS" ]; then bad "opencode ran"; else ok; fi

done_tests
