# dev-harness: Claude-main, OpenCode-worker

Cost-saving workflow for repos created from intent-driven-dev/intent-driven-template.
Claude Code (Opus/Sonnet) plans, reviews and routes. OpenCode (GLM / DeepSeek flash) implements.
Formatting and linting are done by the harness, not by models.

This repo is laid out exactly like a project root, so you can copy pieces straight into a target repo.

## Layout

    openspec/
      config.yaml                      project default schema stays spec-driven (epic and children pass --schema)
      schemas/intent-driven/           child change schema: proposal -> specs -> design -> adr -> tasks
      schemas/epic-intent-driven/      epic schema: vision -> roadmap -> stories (plan only, no apply)
      specs/  changes/                 empty, ready for use
    .agents/skills/
      openspec-epic-management/        epic skill: propose, next, status, sync, replan
      task-breakdown/                  skill: small, self-contained tasks for cheap models
      project-bootstrap/               skill + templates: interview, then PRD.md (stack split into epics) and project docs
    .claude/
      agents/                          oc-dispatch, spec-reviewer, security-reviewer, test-runner, code-searcher
      commands/opsx-epic-*.md          /opsx-epic-propose, -next, -status, -sync, -replan
      commands/bootstrap.md            /bootstrap: generate PRD.md and supporting docs
      hooks/guard-direct-edit.sh       blocks the main session from editing code files (PreToolUse)
      skills/                          symlinks to .agents/skills/* so Claude Code finds them
      hooks/fmt.sh + settings.json     PostToolUse hook: format and safe-fix the edited file
    scripts/
      oc.sh                            dispatch a task to an OpenCode agent, then run fix.sh on what it changed
      fix.sh                           run the stack's formatters and safe lint fixes on given files
      check-generated.sh               fails if regenerating checked-in generated files changes them (any stack)
      gate.sh                          run the stack's build, typecheck, test and other gate checks; print only failures
      stack.sh                         compose .harness/stack.json from stacks/ parts (list, init, show)
      facts.sh                         validate, list, review and ack worker fact files
      dispatch-stats.sh                per-model and per-task dispatch stats from the .git log
      check-epics.sh                   validate the epic breakdown in PRD.md (bootstrap's strict gate)
      plan-check.sh                    check tasks.md (and design tier/assumptions) before apply
      scope-check.sh                   check a worker's diff against its task's Files line (run by oc.sh)
    stacks/                            stack parts: backend-go, backend-fastapi, frontend-tanstack (add your own)
    lefthook.yml                       pre-commit (fix.sh --check) and pre-push (gate.sh), driven by the stack profile
    AGENTS.claude-section.md           routing rules to append to your AGENTS.md
    docs/                              facts.md (worker fact protocol), fact.example.json, schema snippets (already applied here),
                                       and the epic schema's original README

## OpenSpec changes made for this harness

- `intent-driven` design instruction: read decision skills listed in AGENTS.md, record decisions only,
  record UI visual direction, define the API contract for frontend/backend changes.
- `intent-driven` tasks instruction and `templates/tasks.md`: small self-contained tasks with
  Agent / Spec / Files / Context / Done when / Depends on lines, contract-first ordering,
  UI review tasks, no design decisions inside tasks.
- `epic-intent-driven` stories template and instruction: optional **UI impact** field.
- Epic skill and commands create and check children with `intent-driven` (from the merged bundle).

Checked with OpenSpec CLI 2.4.1: both schemas validate, a throwaway change
shows the new instruction text, and the nested task lines still parse (3 tasks, 1 complete).
Not checked: a full epic run through `/opsx-epic-*`, the ADR step, or archive.

Cursor and Copilot adapters from the original bundle are not included (you use Claude Code and OpenCode).
They remain in git history (`bundles/epic-intent-driven.zip`, commits c71aa30 and 7ce0374).

## Bootstrap a new project (/bootstrap)

After installing into a target repo, run `/bootstrap` (optionally with a few lines on the product and stack).
Claude's tokens are the expensive ones, so Claude writes only what needs judgement:
`PRD.md` (stack split into epics, plus operating constraints; checked by `scripts/check-epics.sh`), `AGENTS.md`
(+ `CLAUDE.md` symlink) and a `context:` block in `openspec/config.yaml`. It shows you the epic split for approval first.
Everything else is copied as-is: the `api/openapi.yaml` skeleton, the three `.opencode/agent/` files, the fact protocol
and scripts, and empty stubs for `docs/{ARCHITECTURE,DESIGN,DOMAIN,SECURITY,TESTING}.md`. Stubs are filled when the
first epic that needs them starts, preferably by a cheap model. Existing files are never overwritten (a `.new` copy is
written instead), unknowns become `TODO(question)`, and nothing is committed. Then run `/opsx-epic-propose` for E01.

The bootstrap `AGENTS.md` already contains the routing section, so skip the `cat AGENTS.claude-section.md >> AGENTS.md`
install step if you bootstrap. Keep the two copies in sync when you change routing rules.

## When the vision changes

Three things own the truth: `PRD.md` owns scope (each epic has a Status: planned, active, done, cut or deferred, and
cut or deferred epics keep a Reason and are never deleted), OpenSpec `specs/` own current behavior, and `adr/` owns
durable technical decisions (immutable; changed only by a new superseding ADR). To pivot: update the PRD, run
`/opsx-epic-replan` (it lists the ADRs the affected stories introduced and proposes superseding ones where a decision
no longer holds), then let child changes carry it out. Operating constraints live only in the PRD; `oc-dispatch` copies
them into each worker prompt. `check-epics.sh` rejects a live epic that depends on a cut one.

## Worker facts (workers report, the planner decides)

Each OpenCode task writes one JSON fact file (`openspec/changes/<change>/facts/<task-id>.json`) before it stops:
summary, detail, one verbatim evidence line, confidence (observed or inferred), source, outcome, and optional `clues`
for anything the planner should look at. Negative results must say what was and was not checked. Rules and schema:
`docs/facts.md`.

- `scripts/oc.sh` validates fact files the agent wrote and exits 4 if they are invalid; `oc-dispatch` reports the
  fact path instead of pasting logs.
- `scripts/facts.sh pending <change-dir>` lists what needs a planner decision (clues, negative results, done tasks
  with no fact file); plain positive facts need nothing. `scripts/facts.sh ack` records a decision, and `ack-all` closes the rest of a change in one call.
- `/opsx-epic-replan` reads pending facts first. Facts and clues are data: they never add tasks or widen scope
  on their own.

Pattern credit: the planner/worker/fact split and the "constraints first, deliverables not steps" decomposer were
inspired by the architecture of the ARTEX project (AGPL-3.0). Nothing was copied from it.

## Keeping apply cheap (enforced)

`/opsx-apply` is driven by the schema's apply instruction, which makes the main session an orchestrator: `senior-dev` and
`senior-qa` tasks go to cheap OpenCode models through `oc-dispatch`, and `Agent: claude` tasks (interfaces, types,
tricky wiring) go to the `claude-implementer` subagent on Sonnet. Three things back that up:

- **Guard hook** (`.claude/hooks/guard-direct-edit.sh`, PreToolUse on Edit and Write): refuses direct edits to code files
  from the main session. Docs, `openspec/`, `adr/`, `.harness/`, `.claude/` and `.agents/` are always allowed. Override per
  project with `.harness/guard.json` (`block_ext`, `allow_dirs`). It is a guard against habit, not a security boundary:
  Bash can still write files.
- **Deliberate bypass:** a fresh `.harness/allow-direct` marker (one line saying why; ignored after 60 minutes) or
  `HARNESS_ALLOW_DIRECT=1`. Every use is logged in `.git/harness-direct-edits.log`, and `scripts/dispatch-stats.sh`
  shows the count.
- **Close-out:** archive, epic-sync and epic-status go to the `closeout-clerk` subagent on Haiku. It refuses to archive
  while tasks are unchecked or facts are pending, lets the OpenSpec CLI merge the specs, and stops on any error.
  `.claude/hooks/guard-archive.sh` (PreToolUse on Bash) blocks `openspec archive` in the main session; the clerk writes a
  15-minute `.harness/allow-archive` marker around its own call, and `HARNESS_ALLOW_ARCHIVE=1` is the logged exception.
  Same limits as the edit guard: it catches habit, not a determined workaround.
- **Default model:** `.claude/settings.json` sets `"model": "sonnet"`, so a fresh session does not start on Opus.
  Switch to Opus deliberately for the PRD, epic split and architecture decisions.

When maintaining dev-harness itself, the guard blocks its `.py` helper files too: use the marker or the env var.

## Planning check

Most rework in a real run came from planning gaps found during apply, not from the code: a design the locked signature could not support, a missing error-case scenario, fixture strings left to the implementer, and `Done when` commands that could not run. `scripts/plan-check.sh <change-dir>` catches the mechanical ones for free before any dispatch (missing task fields, unknown `Depends on`, scenario names not in the specs, a command whose program or package script does not exist, `--strict` that already fails, wording that hands a decision to the implementer). `/opsx-apply` runs it first, and the tasks instruction asks for the signature and fixture checks by reading.

## Design tiers, assumptions and scope (from specwright and EGM)

Three cheap checks that move work off Claude, adapted from the community schemas
[specwright](https://github.com/sh1ny/specwright) (MIT) and
[openspec-schema-egm](https://github.com/lutfi-zain/openspec-schema-egm):

- **Tier.** The design starts with a triage of six triggers checked against the code: new components, state,
  concurrency, boundaries (stored formats, migrations, public interfaces, new dependencies), unbounded volume, risk.
  No trigger means `TIER: LIGHT`: a few lines of design, normally no ADR and no `Agent: claude` tasks, and `oc.sh` uses
  `OC_DEV_MODEL_LIGHT` / `OC_REVIEW_MODEL_LIGHT` when set (the cheaper model writes, the other one reviews). Any trigger, `Risk: high`, or a missing line means FULL.
- **Assumptions.** Claims about existing code cite `path:line`. Claude reads only what a decision rests on; anything
  unchecked becomes `A1, A2, ...` in `## Assumptions` with the command that settles it, and a `Verify A<n>:` task
  (read-only, `Files: none`) has a cheap worker check it before the tasks that depend on it. A disproved assumption
  stops those tasks until the design is amended. `plan-check.sh` errors on an assumption with dependents and no
  verify task.
- **Scope.** With `OC_CHANGE` and `OC_TASK` set, `oc.sh` runs `scripts/scope-check.sh` after the worker: every changed
  file must be on the task's `Files:` line (backticked paths, `dir/` prefixes or globs), apart from the task's own fact
  file and globs in `.harness/scope.json` `{"allow": [...]}`. Out-of-scope files give exit 5 and are listed; nothing is
  reverted automatically. Editing `tasks.md` or another task's fact file counts as out of scope.
  `dispatch-stats.sh` shows a `scope` column per model.

## Testing the harness

- `bash tests/harness/run.sh`: tests for `scope-check.sh`, `plan-check.sh`, `oc.sh` (model choice per tier, the
  reviewer guard, exit codes 3/4/5/6, the log line) and `dispatch-stats.sh`. Each test runs in a throwaway git repo
  with a fake `opencode`, so no model is called. Runs in the lefthook pre-push hook of this repo only.
- `bash tests/harness/live-smoke.sh`: three real dispatches (LIGHT senior-dev, LIGHT review, FULL senior-dev) in a
  throwaway repo, using your `OC_*` models. Harness errors fail it; a worker leaving its Files line is a warning.
  Costs a few cheap-model calls; run it after changing `oc.sh`, the agent files or your model ids.

## Lint fix rounds

If a worker leaves lint errors the harness cannot auto-fix, the commit hook refuses the commit and the clean-tree rule used to refuse the next dispatch, so only a manual marker got you out. Now `scripts/oc.sh` records the run's files in `.git/harness-pending-fix`. A dispatch for the same task id is allowed on that dirty tree as long as every dirty file is on the list (an unrelated change still refuses). Apply sends a lint-only fix round with just the lint output and skips review for it. The same list is written when the scope check fails (exit 5), so after the planner removes the strays or adds them to `Files:`, the same task can be dispatched again on the dirty tree.

## Lean tests and review

Agent-written tests and extra review rounds cost time, and the evidence that more of them improves results is thin (one study
of agents on SWE-bench found that changing how many tests agents write did not significantly change outcomes). So the
harness keeps them proportional to risk:

- **Risk line:** every proposal states `Risk: low | standard | high`. When unsure, standard.
- **Tests:** a `senior-dev` task writes its scenario tests and the implementation together: one test per named scenario plus at
  most two listed edge cases, each able to fail (see "Test budget" in `docs/TESTING.md`). `senior-qa` is only for high risk or
  tests that span components. `Done when` also names 1 to 3 existing tests that must still pass.
- **Review:** per story: `spec-reviewer` reads the whole change before archive. A single task is reviewed only if it
  touches auth, permissions, a data migration, a public API contract or personal data (never on low risk): standard runs
  `adversarial-reviewer`, high adds `spec-reviewer`. Spec drafts get one review round. Only blockers trigger a fix round.

Not measured yet: whether this shortens real runs. `scripts/dispatch-stats.sh` shows dispatch counts, not durations.

## Debugging a run (traces)

Every OpenCode dispatch saves the worker's event stream (`opencode run --format json`) to `.git/harness-traces/<UTC time>-<task>-<agent>.jsonl`, and `oc.sh` prints a short summary instead of raw JSON. Read a run later with `scripts/oc-trace.sh`:

- `scripts/oc-trace.sh list` lists recent runs: wall time, tool time, model wait, steps, tool calls, failures.
- `scripts/oc-trace.sh <task-id>` lists every run of a task and shows the latest in detail; `scripts/oc-trace.sh <trace-file>` shows one run.
- The detail shows wall time split into tool time and model wait, tool calls by type with failures, the shell commands in order with their duration and exit code, repeated test or build commands, files written, the longest silences between events, tokens, error events and the last message.

Read it like this: a long silence before a tool call is a slow model or provider; a long shell command is a slow test or build; a repeated test command with a failure in between is a fix loop. `scripts/dispatch-stats.sh` also lists worker time per agent and the five slowest runs with their trace names. Set `OC_TRACE=0` to switch it off, `OC_TRACE_KEEP=<n>` to keep fewer than the newest 300. Built from a real OpenCode 2.6 sample; event types for tool errors, permission requests and subagents were not seen yet, so error events are shown as they come.

## Watching the savings

`scripts/oc.sh` logs one line per dispatch inside `.git/` (set `OC_TASK=<tasks.md id>`; `oc-dispatch` does). Run
`scripts/dispatch-stats.sh` for runs and failures per model, and tasks that took 3+ dispatches, which is where the cheap
flow leaks money: after two failed rounds a task should escalate. For Claude's own token use, run the `explain-usage`
skill after a session.

## OpenSpec CLI setup (once per machine)

    npm install -g @fission-ai/openspec
    openspec init --tools claude     # installs the /openspec-* workflow skills for this machine

Leave `schema: spec-driven` as the default in `openspec/config.yaml`. Create the epic with
`--schema epic-intent-driven` and each child change with `--schema intent-driven`.
The epic skill also needs the skills listed in `openspec/schemas/intent-driven/skills.txt`
(from intent-driven-dev/skills) for the ADR step.

## Install into a target repo

From the target repo root, with this repo cloned next to it:

    cp -a ../dev-harness/openspec ../dev-harness/.agents ../dev-harness/.claude .
    mkdir -p scripts && cp ../dev-harness/scripts/*.sh scripts/ && chmod +x scripts/*.sh .claude/hooks/fmt.sh
    cp ../dev-harness/lefthook.yml .
    ../dev-harness/scripts/stack.sh init backend-fastapi frontend-tanstack   # pick your parts: stack.sh list
    mkdir -p docs && cp ../dev-harness/docs/facts.md ../dev-harness/docs/fact.example.json docs/
    cat ../dev-harness/AGENTS.claude-section.md >> AGENTS.md
    ln -sf AGENTS.md CLAUDE.md          # skip if CLAUDE.md already exists
    npx lefthook install                # needs lefthook; skip if you don't want git hooks

`cp -a` keeps the symlinks in `.claude/skills/`. If the target already has `openspec/config.yaml`,
`.claude/settings.json` or `.agents/`, merge instead of overwriting (keep your config.yaml; merge the `hooks` block).
Requires `python3` for the scripts. Do not copy `stacks/` into the project: `stack.sh` reads it from the dev-harness clone
(or `HARNESS_HOME`). Formatter and test tools are found in `node_modules/.bin`, `.venv/bin` or on PATH, and a tool that is
not installed is skipped with a note.

## Configure models

Put your real OpenCode model ids in your shell profile (check `opencode models`):

    export OC_DEV_MODEL="opencode-go/glm-5.3-flash"
    export OC_QA_MODEL="opencode-go/deepseek-v4.1-flash"
    export OC_REVIEW_MODEL="opencode-go/deepseek-v4.1-flash"
    # TIER: LIGHT changes: swap author and reviewer so the cheaper model writes the code
    export OC_DEV_MODEL_LIGHT="opencode-go/deepseek-v4.1-flash"
    export OC_REVIEW_MODEL_LIGHT="opencode-go/glm-5.3-flash"

On Windows, set them once as user environment variables so every program (terminal, Claude desktop app, Git Bash)
sees them, then restart Claude Code:

    $m = @{
      OC_DEV_MODEL          = 'opencode-go/glm-5.3-flash'
      OC_QA_MODEL           = 'opencode-go/deepseek-v4.1-flash'
      OC_REVIEW_MODEL       = 'opencode-go/deepseek-v4.1-flash'
      OC_DEV_MODEL_LIGHT    = 'opencode-go/deepseek-v4.1-flash'
      OC_REVIEW_MODEL_LIGHT = 'opencode-go/glm-5.3-flash'
    }
    $m.GetEnumerator() | ForEach-Object { [Environment]::SetEnvironmentVariable($_.Key, $_.Value, 'User') }

The reviewer must be a different model from the author. `oc.sh` refuses (exit 6) when the reviewer and the
`senior-dev` model resolve to the same id for the change's tier, so set the two `_LIGHT` variables together.
(`OC_QA_MODEL_LIGHT` also exists, but senior-qa runs only on `Risk: high` changes, which are always FULL.)

Or set `model:` per agent in `.opencode/agent/*.md` and leave the variables unset.

`oc.sh` also stops a stalled run: after `OC_TIMEOUT` seconds (default 540, `0` turns it off) it kills the whole OpenCode process tree, prints `stalled`, and exits 124. A run that hangs otherwise holds the dispatcher until its 10 minute Bash limit, and the worker can keep writing into your tree afterwards. The default stays under that limit. Each run's length is printed as `elapsed=` and kept in `.git/harness-dispatch-times.log`.

## Choosing your stack (.harness/stack.json)

Nothing in the scripts is tied to a language or an API style. `scripts/stack.sh init <backend part> [<frontend part>]`
writes the project's `.harness/stack.json` (formatters, gate checks, commands), and `fix.sh`, `gate.sh`, the git hooks and
`test-runner` read it. Included parts are starting points: `backend-go`, `backend-fastapi`, `frontend-tanstack`.
They carry recommendations (for example "write the interface first, generate stubs, never hand-edit them") that you can
take or delete. If your project checks in generated files, add a gate entry using `scripts/check-generated.sh "<regenerate
command>"`. Add your own stack by copying the closest part (see `stacks/README.md`).

## Check before first use (untested against live tools)

- `opencode run --help`: confirm `--agent` and `-m` flags on your version.
- Agent names match `.opencode/agent/` (senior-dev, senior-qa, adversarial-reviewer).
- Keep the template's senior-dev routing in openspec/config.yaml commented out.
- Hook behavior (stdin JSON, exit code 2 feeding stderr back to Claude) matches your Claude Code version.
- The guard hook was tested with simulated hook input (block, allow, marker, stale marker, env bypass, overrides); not yet inside a live Claude Code session, and whether `"model": "sonnet"` in project settings applies on your Claude Code version is unverified.
- `stack.sh`, `fix.sh` and `gate.sh` were tested on a scratch FastAPI project (ruff, pytest, mypy, generated-code check) and a Go + TanStack profile composition only; the Go and Biome commands themselves were not run.
- `scripts/facts.sh`, `check-epics.sh` and `dispatch-stats.sh` are tested on sample data only; `oc.sh`'s fact validation and dispatch log have not been run against a live OpenCode.
- The `/opsx-epic-*` commands were copied from the Cursor adapters; confirm Claude Code lists them.

## Smoke test

Commit everything, then in Claude Code:

    Use oc-dispatch to run senior-qa with the task: "List the acceptance scenarios in
    openspec/changes/<name>/specs and write nothing."

Expect a short report with exit=0.
