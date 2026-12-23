#!/usr/bin/env bash
# Run the harness script tests. No model is called: a fake opencode stands in.
# usage: tests/harness/run.sh [test file...]      exit 0 = all passed
# Live check against real OpenCode models (costs a few cheap calls): tests/harness/live-smoke.sh
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR/../.." || exit 2

if [ "$#" -eq 0 ]; then set -- "$DIR"/test_*.sh; fi
status=0
for f in "$@"; do
  bash "$f" || status=1
done
[ "$status" -eq 0 ] && echo "harness tests: all passed" || echo "harness tests: FAILED"
exit "$status"
