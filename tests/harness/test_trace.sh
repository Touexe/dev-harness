#!/usr/bin/env bash
# scripts/oc-trace.sh and the trace saving in scripts/oc.sh. Event shapes follow a real `opencode run --format json`
# sample (step_start, tool_use with state.time start/end, step_finish with tokens, text).
. "$(dirname "$0")/lib.sh"
C=openspec/changes/c1

# A run: 3 steps over 100s. A 40s model silence before the first tool call, a write, a test run that fails (exit 1)
# and is run again, then a final message. A startup warning line that is not JSON comes first.
events() {
  cat > "$1" <<'EOF'
warning: something printed before the json started
{"type":"step_start","timestamp":1000000,"sessionID":"ses_a","part":{"type":"step-start"}}
{"type":"tool_use","timestamp":1045500,"sessionID":"ses_a","part":{"type":"tool","tool":"write","state":{"status":"completed","input":{"path":"src/add.js","content":"x"},"output":"ok","time":{"start":1045000,"end":1045500}}}}
{"type":"step_finish","timestamp":1046000,"sessionID":"ses_a","part":{"reason":"tool-calls","cost":0,"tokens":{"input":1000,"output":80,"reasoning":10,"cache":{"read":0,"write":0}}}}
{"type":"step_start","timestamp":1047000,"sessionID":"ses_a","part":{"type":"step-start"}}
{"type":"tool_use","timestamp":1062000,"sessionID":"ses_a","part":{"type":"tool","tool":"shell","state":{"status":"completed","input":{"command":"pnpm test"},"output":"1 failed","metadata":{"exit":1},"time":{"start":1048000,"end":1062000}}}}
{"type":"step_finish","timestamp":1063000,"sessionID":"ses_a","part":{"reason":"tool-calls","cost":0,"tokens":{"input":1200,"output":50,"reasoning":0,"cache":{"read":0,"write":0}}}}
{"type":"step_start","timestamp":1064000,"sessionID":"ses_a","part":{"type":"step-start"}}
{"type":"tool_use","timestamp":1090000,"sessionID":"ses_a","part":{"type":"tool","tool":"shell","state":{"status":"completed","input":{"command":"pnpm test"},"output":"ok","metadata":{"exit":0},"time":{"start":1065000,"end":1090000}}}}
{"type":"step_finish","timestamp":1091000,"sessionID":"ses_a","part":{"reason":"tool-calls","cost":0,"tokens":{"input":1300,"output":40,"reasoning":0,"cache":{"read":0,"write":0}}}}
{"type":"text","timestamp":1100000,"sessionID":"ses_a","part":{"text":"Added add() and the test passes.","time":{"start":1099900,"end":1100000}}}
EOF
}

t "oc-trace detail: wall time, tool vs model wait, repeated test command, failure, gap, written file, tokens"
EV=$(mktemp); events $EV
run bash scripts/oc-trace.sh $EV
expect_rc 0
expect_out "wall 100s  = tools 40s \+ model wait 60s  steps 3"
expect_out "shell x2 39s \(1 failed\)"
expect_out "repeated test/build commands: pnpm test x2"
expect_out "wrote/edited: src/add.js"
expect_out "longest silences: 4[0-9]s \(step_start -> write start\)"
expect_out "tokens: in 3500  out 170  reasoning 10"
expect_out "1 non-JSON line.*warning: something printed"
expect_out "last message: Added add\(\) and the test passes"
expect_out "exit 1"

t "oc-trace --tail: last message, non-JSON lines and a one-line summary"
EV=$(mktemp); events $EV
run bash scripts/oc-trace.sh --tail $EV
expect_out "Added add\(\) and the test passes"
expect_out "non-JSON output"
expect_out "trace: wall 100s \(tools 40s, model wait 60s\), 3 steps, 3 tool calls \(1 failed\)"

t "oc-trace on a plain-text run (no JSON): shows the raw lines, does not crash"
PL=$(mktemp); printf 'line one\nline two\n' > $PL
run bash scripts/oc-trace.sh $PL
expect_rc 0
expect_out "no JSON events"
run bash scripts/oc-trace.sh --tail $PL
expect_out "line two"

t "oc.sh saves the trace, adds --format json, and prints the summary instead of raw JSON"
EV=$(mktemp); events $EV
FAKE_EVENTS=$EV FAKE_WRITES="src/add.js" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 0
expect_args "--format json"
n=$(ls .git/harness-traces/*-1.1-senior-dev.jsonl 2>/dev/null | wc -l)
if [ "$n" -eq 1 ]; then ok; else bad "want 1 trace for task 1.1, found $n"; fi
expect_out "worker output and trace summary"
expect_out "Added add\(\) and the test passes"
expect_no '"type":"step_start"'
tl="$(tail -n 1 .git/harness-dispatch-times.log)"
case "$tl" in *"-1.1-senior-dev.jsonl") ok ;; *) bad "times log lacks the trace name: $tl" ;; esac

t "oc-trace by task id and list find the saved runs"
EV=$(mktemp); events $EV
FAKE_EVENTS=$EV FAKE_WRITES="src/add.js" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  bash scripts/oc.sh senior-dev "task" >/dev/null 2>&1
run bash scripts/oc-trace.sh 1.1
expect_rc 0
expect_out "senior-dev"
expect_out "wall 100s"
run bash scripts/oc-trace.sh list
expect_out "1\.1 +senior-dev"
run bash scripts/oc-trace.sh 9.9
expect_rc 1

t "OC_TRACE=0: plain output, no trace directory, no --format json"
OC_TRACE=0 FAKE_WRITES="src/add.js" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  run bash scripts/oc.sh senior-dev "task"
expect_rc 0
expect_out "log tail"
if grep -q -- "--format" "$FAKE_ARGS"; then bad "args have --format"; else ok; fi
if [ -d .git/harness-traces ]; then bad "trace dir created"; else ok; fi

t "OC_TRACE_KEEP prunes the oldest traces"
mkdir -p .git/harness-traces
for i in 1 2 3 4; do : > .git/harness-traces/2026010${i}T000000Z-9.${i}-senior-dev.jsonl; sleep 1; done
OC_TRACE_KEEP=2 FAKE_WRITES="src/add.js" FAKE_FACT=$C/facts/1.1.json OC_TASK=1.1 OC_CHANGE=$C \
  bash scripts/oc.sh senior-dev "task" >/dev/null 2>&1
n=$(ls .git/harness-traces/*.jsonl | wc -l)
if [ "$n" -eq 2 ]; then ok; else bad "kept $n traces, want 2"; fi

t "an error event is shown in the detail and the tail"
EV=$(mktemp)
printf '%s\n' '{"type":"step_start","timestamp":1000,"sessionID":"s","part":{"type":"step-start"}}' \
  '{"type":"error","timestamp":2000,"sessionID":"s","error":{"name":"APIError","message":"rate limited"}}' > $EV
run bash scripts/oc-trace.sh $EV
expect_out "1 error event.*rate limited"
run bash scripts/oc-trace.sh --tail $EV
expect_out "error event"
expect_out "rate limited"

done_tests
