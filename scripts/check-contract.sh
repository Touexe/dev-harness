#!/usr/bin/env bash
# Fails if code generated from the OpenAPI spec (Go server stubs, TypeScript client types)
# is out of date. Skips quietly if the project has no spec.
#
# Config (env vars, or edit the defaults):
#   OPENAPI_SPEC  path to the spec          default: api/openapi.yaml
#   GEN_CMD       command that regenerates  default: make generate
#                 e.g. "oapi-codegen -config api/oapi.yaml api/openapi.yaml && npx openapi-typescript api/openapi.yaml -o web/src/api/schema.d.ts"
set -uo pipefail

SPEC="${OPENAPI_SPEC:-api/openapi.yaml}"
GEN_CMD="${GEN_CMD:-make generate}"

[ -f "$SPEC" ] || { echo "contract: no $SPEC, skipped"; exit 0; }

snapshot() {
  git ls-files -m -o --exclude-standard -z | sort -z | xargs -0 -r sha1sum 2>/dev/null | sha1sum
}

BEFORE=$(snapshot)
if ! bash -c "$GEN_CMD" >/tmp/contract-gen.log 2>&1; then
  echo "contract: generation command failed: $GEN_CMD"
  tail -n 15 /tmp/contract-gen.log
  exit 1
fi
AFTER=$(snapshot)

if [ "$BEFORE" != "$AFTER" ]; then
  echo "contract: generated code is out of date with $SPEC. Regenerate and commit:"
  echo "  $GEN_CMD"
  exit 1
fi
echo "contract: up to date"
