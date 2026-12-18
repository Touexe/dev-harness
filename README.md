# Claude-main, OpenCode-worker kit

For repos created from intent-driven-dev/intent-driven-template.

## Install

From your repo root:

    cp -r claude-oc-kit/.claude .
    mkdir -p scripts && cp claude-oc-kit/scripts/oc.sh scripts/ && chmod +x scripts/oc.sh
    cat claude-oc-kit/AGENTS.claude-section.md >> AGENTS.md
    ln -sf AGENTS.md CLAUDE.md        # skip if CLAUDE.md already exists

## Configure models

Put your real OpenCode model ids in your shell profile (check `opencode models`):

    export OC_DEV_MODEL="<provider>/<glm-flash-id>"
    export OC_QA_MODEL="<provider>/<deepseek-flash-id>"
    export OC_REVIEW_MODEL="<provider>/<deepseek-flash-id>"

Or set `model:` per agent in `.opencode/agent/*.md` and leave the variables unset.

## Check before first use

- `opencode run --help` : confirm `--agent` and `-m` flags exist on your version.
- Confirm agent names match the files in `.opencode/agent/` (senior-dev, senior-qa, adversarial-reviewer).
- Keep the template's senior-dev routing lines in openspec/config.yaml commented out.

## Smoke test

Commit everything, then in Claude Code:

    Use oc-dispatch to run senior-qa with the task: "List the acceptance scenarios in
    openspec/changes/<name>/specs and write nothing." 

Expect a short report with exit=0.
