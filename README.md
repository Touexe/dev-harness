# dev-harness: Claude-main, OpenCode-worker

Cost-saving workflow for repos created from intent-driven-dev/intent-driven-template.
Claude Code (Opus/Sonnet) plans, reviews and routes. OpenCode (GLM / DeepSeek flash) implements.
Formatting and linting are done by the harness, not by models.

## Layout

    .claude/agents/          subagents: oc-dispatch, spec-reviewer, security-reviewer, test-runner, code-searcher
    .claude/hooks/fmt.sh     PostToolUse hook: format + safe-fix the edited file
    .claude/settings.json    registers the hook
    scripts/oc.sh            dispatch a task to an OpenCode agent, then run fix.sh on what it changed
    scripts/fix.sh           biome (safe fixes) + gofmt/goimports on given files
    scripts/check-contract.sh  fails if generated API code is stale vs the OpenAPI spec
    lefthook.yml             pre-commit (biome, gofmt) and pre-push (go vet/test, tsc, contract)
    skills/task-breakdown/   skill: write small, self-contained tasks for cheap models
    bundles/epic-intent-driven.zip  OpenSpec schemas (epic + intent-driven child) with the harness changes applied
    docs/                    schema snippets (already applied in the bundle; kept for projects with their own schema)
    AGENTS.claude-section.md routing rules to append to your AGENTS.md

## OpenSpec bundle changes

`bundles/epic-intent-driven.zip` is the merged epic + intent-driven schema, patched for this harness:

- `intent-driven` design instruction: read decision skills listed in AGENTS.md, record decisions only,
  record UI visual direction, define the API contract for frontend/backend changes.
- `intent-driven` tasks instruction and `templates/tasks.md`: small self-contained tasks with
  Agent / Spec / Files / Context / Done when / Depends on lines, contract-first ordering,
  UI review tasks, no design decisions inside tasks.
- `epic-intent-driven` stories template and instruction: optional **UI impact** field.

Checked with OpenSpec CLI 2.4.1: both schemas pass `openspec schema validate`; a throwaway change shows the
new instruction text; the nested task lines still parse (3 tasks, 1 complete).
Not checked: a full epic run through `/opsx-epic-*`, the ADR step, or archive.

Install the bundle: unzip it, copy `openspec/schemas/*`, `.agents/skills/openspec-epic-management/` and the
`opsx-epic-*` command files into the target repo (see the README inside the zip).

## Install (into a target repo)

From the target repo root, with this repo cloned next to it:

    cp -r ../dev-harness/.claude .
    mkdir -p scripts && cp ../dev-harness/scripts/*.sh scripts/ && chmod +x scripts/*.sh .claude/hooks/fmt.sh
    cp ../dev-harness/lefthook.yml .
    cat ../dev-harness/AGENTS.claude-section.md >> AGENTS.md
    ln -sf AGENTS.md CLAUDE.md          # skip if CLAUDE.md already exists
    mkdir -p .claude/skills && cp -r ../dev-harness/skills/task-breakdown .claude/skills/
    npx lefthook install                # needs lefthook; skip if you don't want git hooks

If the target repo already has `.claude/settings.json`, merge the `hooks` block instead of overwriting.
Requires `jq` or `python3` for the hook. Biome is found at `node_modules/.bin/biome` or on PATH.

## Configure models

Put your real OpenCode model ids in your shell profile (check `opencode models`):

    export OC_DEV_MODEL="<provider>/<glm-flash-id>"
    export OC_QA_MODEL="<provider>/<deepseek-flash-id>"
    export OC_REVIEW_MODEL="<provider>/<deepseek-flash-id>"

Or set `model:` per agent in `.opencode/agent/*.md` and leave the variables unset.

## API contract check (Go + TanStack)

Set the spec path and the regeneration command (defaults: `api/openapi.yaml`, `make generate`):

    export OPENAPI_SPEC=api/openapi.yaml
    export GEN_CMD="oapi-codegen -config api/oapi.yaml api/openapi.yaml && npx openapi-typescript api/openapi.yaml -o web/src/api/schema.d.ts"

## Check before first use (untested against live tools)

- `opencode run --help`: confirm `--agent` and `-m` flags on your version.
- Agent names match `.opencode/agent/` (senior-dev, senior-qa, adversarial-reviewer).
- Keep the template's senior-dev routing in openspec/config.yaml commented out.
- Hook behavior (stdin JSON, exit code 2 feeding stderr back to Claude) matches your Claude Code version.
- Biome flags: `biome check --write --no-errors-on-unmatched` on your Biome version.

## Smoke test

Commit everything, then in Claude Code:

    Use oc-dispatch to run senior-qa with the task: "List the acceptance scenarios in
    openspec/changes/<name>/specs and write nothing."

Expect a short report with exit=0.
