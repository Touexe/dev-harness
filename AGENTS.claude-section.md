## Model routing (Claude Code is the orchestrator)

Append this section to AGENTS.md (CLAUDE.md should be a symlink to AGENTS.md).

- Claude Code drives the whole OpenSpec lifecycle: explore, propose, specs, design, ADR, tasks, verify, archive.
- Opus: proposal, specs, design, ADRs, and any architectural or security-sensitive decision.
- Sonnet: tasks.md generation, review, escalation when a cheap model fails twice.
- Haiku subagents: read-only search, test output, log digging only.
- Never write `src` or test code directly for a planned task. Delegate through the `oc-dispatch` subagent:
  - senior-dev for implementation (TDD, red-green-refactor)
  - senior-qa for acceptance tests
  - adversarial-reviewer to attack spec drafts (author and reviewer must be different models)
- Leave the template's own senior-dev routing in openspec/config.yaml commented out. Claude is the router.
- Commit before every dispatch. A refused dispatch on a dirty tree is correct behavior.
- Every task prompt to OpenCode must include: the change folder path, the Gherkin scenarios to satisfy,
  exact file paths, and the instruction to touch nothing else.
- After each dispatch: run `test-runner`, then `spec-reviewer`. Do not mark tasks done on a FAIL.
- After two failed fix rounds on one task, take it over on Sonnet (or Opus if it is architectural).
- Run `security-reviewer` once before archive.
- Skip the full flow for small fixes (roughly under one session): edit directly, run tests, commit.
- Do not route Claude models through OpenCode. Claude work stays in Claude Code.
