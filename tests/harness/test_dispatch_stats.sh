#!/usr/bin/env bash
# scripts/dispatch-stats.sh: reads old 7-column and new 8-column log lines.
. "$(dirname "$0")/lib.sh"

t "mixed 7- and 8-column log lines are counted, scope failures are not clean"
LOGF="$(mktemp)"
printf '2026-01-01T00:00:00Z\t1.1\tsenior-dev\tm/a\t0\t0\t0\n' > "$LOGF"
printf '2026-01-01T00:00:01Z\t1.2\tsenior-dev\tm/a\t0\t0\t0\t1\n' >> "$LOGF"
printf '2026-01-01T00:00:02Z\t1.3\tsenior-dev\tm/a\t0\t0\t0\t0\n' >> "$LOGF"
run bash scripts/dispatch-stats.sh "$LOGF"
expect_rc 0
expect_out "runs clean exit!=0 lint facts scope"
expect_out "senior-dev +m/a +3 +2 +0 +0 +0 +1"
expect_out "dispatches: 3"

t "worker time from the times log: total, per agent, slowest runs with their trace names (4- and 5-column lines)"
D="$(mktemp -d)"
printf '2026-01-01T00:00:00Z\t1.1\tsenior-dev\tm/a\t0\t0\t0\t0\n' > "$D/harness-dispatch.log"
printf '2026-01-01T00:01:00Z\t1.1\tsenior-dev\t95\t20260101T000000Z-1.1-senior-dev.jsonl\n' > "$D/harness-dispatch-times.log"
printf '2026-01-01T00:02:00Z\t1.2\tadversarial-reviewer\t30\n' >> "$D/harness-dispatch-times.log"
run bash scripts/dispatch-stats.sh "$D/harness-dispatch.log"
expect_rc 0
expect_out "worker time: 2m05s over 2 runs"
expect_out "senior-dev +1 runs +1m35s +avg 95s"
expect_out "95s +task 1.1 +senior-dev +20260101T000000Z-1.1-senior-dev.jsonl"
expect_out "30s +task 1.2 +adversarial-reviewer +\(not traced\)"

done_tests
