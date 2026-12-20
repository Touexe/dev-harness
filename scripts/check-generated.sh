#!/usr/bin/env bash
# Fails if running a code-generation command changes the working tree, i.e. generated files that are checked in
# (API stubs, client types, exported specs, protobuf/GraphQL output, ORM clients, ...) are stale.
# Stack-neutral: you give it the command. Typically listed in the "gate" section of .harness/stack.json.
#
# usage: scripts/check-generated.sh "<command that regenerates everything>"
#        GEN_CMD="<command>" scripts/check-generated.sh
# exit 0 = up to date, 1 = stale or the command failed, 2 = no command given
set -uo pipefail

GEN_CMD="${1:-${GEN_CMD:-}}"
[ -n "$GEN_CMD" ] || { echo "generated: give the regeneration command (argument or GEN_CMD)" >&2; exit 2; }

snapshot() {
  git ls-files -m -o --exclude-standard -z | sort -z | xargs -0 -r sha1sum 2>/dev/null | sha1sum
}

LOG=$(mktemp /tmp/generated-XXXXXX.log)
BEFORE=$(snapshot)
if ! bash -c "$GEN_CMD" >"$LOG" 2>&1; then
  echo "generated: command failed: $GEN_CMD"
  tail -n 15 "$LOG"
  exit 1
fi
AFTER=$(snapshot)

if [ "$BEFORE" != "$AFTER" ]; then
  echo "generated: checked-in generated files are out of date. Regenerate and commit:"
  echo "  $GEN_CMD"
  exit 1
fi
echo "generated: up to date"
