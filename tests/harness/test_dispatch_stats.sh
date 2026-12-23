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

done_tests
