#!/usr/bin/env bash
# Fails if generated contract code is out of date: server stubs and client types generated from the OpenAPI
# spec (spec-first stacks), or the spec exported from the app plus client types (code-first stacks).
# Skips quietly if the project has no spec.
#
# Config (env vars, or edit the defaults):
#   OPENAPI_SPEC  path to the spec          default: contract.spec in .harness/stack.json, else api/openapi.yaml
#   GEN_CMD       command that regenerates  default: contract.gen in .harness/stack.json, else make generate
set -uo pipefail

# Config: env vars win, then .harness/stack.json (contract.spec / contract.gen), then the defaults below.
PROFILE=".harness/stack.json"
if [ -f "$PROFILE" ] && command -v python3 >/dev/null 2>&1; then
  P_SPEC=$(python3 -I -c 'import json;print(json.load(open(".harness/stack.json")).get("contract",{}).get("spec") or "")' 2>/dev/null)
  P_GEN=$(python3 -I -c 'import json;print(json.load(open(".harness/stack.json")).get("contract",{}).get("gen") or "")' 2>/dev/null)
fi
SPEC="${OPENAPI_SPEC:-${P_SPEC:-api/openapi.yaml}}"
GEN_CMD="${GEN_CMD:-${P_GEN:-make generate}}"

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
