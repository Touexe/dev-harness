---
name: project-bootstrap
description: Bootstrap a new project's planning docs from a short interview: PRD.md with the stack broken into epics, AGENTS.md, ARCHITECTURE, DESIGN, DOMAIN, SECURITY, TESTING, an OpenAPI skeleton, OpenCode agent files and OpenSpec project context. Use when starting a project, or when the user asks for a PRD, epics breakdown, or project docs for the harness.
---

# Project bootstrap

Turn a few answers about the product into a consistent set of planning docs that the rest of the harness
(epic skill, task-breakdown, oc-dispatch, reviewers) reads. Templates live in `templates/` next to this file.

## Rules

- Run from the target repo root, not from dev-harness itself. If `openspec/` is missing, say the harness is not installed and stop.
- Never overwrite an existing file. If one exists, write the new version next to it as `<name>.new` and say so.
- Never invent facts. Anything the user did not say becomes `TODO(question): ...` in the doc and is listed in the final report. A TODO is better than a plausible guess, because cheap models will treat guesses as spec.
- The PRD is the source of truth. Every other doc is derived from it and must not contradict it.
- Do not write roadmap, story status or ADRs. The epic schema and change workflow own those.
- Do not commit. The user reviews first.

## Step 1: Inspect

Check which of these already exist: `PRD.md`, `AGENTS.md`, `CLAUDE.md`, `docs/`, `.harness/stack.json`, `api/`, `.opencode/agent/`, `openspec/config.yaml`, and manifests (`go.mod`, `pyproject.toml`, `package.json`). Existing code is evidence: read manifests and the top-level layout so the stack question can be answered by confirming, not asking.

## Step 2: Interview

Ask at most one round with AskUserQuestion (max 4 questions), then one free-text follow-up only if the product is still unclear. Cover:

1. **Product**: one or two sentences, who uses it, what outcome they get. Free text.
2. **Stack**: no default. If code or `.harness/stack.json` already shows it, confirm in one line. Otherwise ask, offering the parts from `scripts/stack.sh list` (one backend, plus a frontend or none), for example FastAPI + TanStack or Go + TanStack. If their stack is not listed (Django, NestJS, Rails, ...), do not guess commands: add a new part by copying the closest one in `stacks/` (see `stacks/README.md`) and fill it from what they tell you, with `TODO(question)` for anything unknown. Parts are recommendations; the user can change anything in `.harness/stack.json`. Also ask hosting and datastore.
3. **Scope shape**: MVP only, or MVP plus later phases. Whether there are multiple user roles.
4. **Constraints**: compliance, data residency, offline, self-hosted or local-only LLM, team size, deadline.

If the user already gave this in conversation, do not ask again; confirm in one line and go.

## Step 3: Constraints, then PRD.md

**Constraints first.** Before decomposing anything, pull out the operator's rules about what agents may and may not do
(for example "never touch production", "only change the billing module", "no new dependencies") and put them in the
PRD's "Operating constraints for agents" table:
- `deny` for forbidden operations, `allow` for an explicitly bounded scope. When unsure which, use `deny`.
- Only constraints the user actually stated or emphasized. Record the quote or source in the last column. Never invent one.
- Self-contained: replace "the current repo/service/database" with the concrete name. These rules are copied into other
  prompts later and cannot be resolved out of context.
- If the user stated none, delete the example rows and move on.

Then write the PRD from `templates/PRD.md`. The epic breakdown is the most important part. A goal here is a
verifiable deliverable a user would recognise, never a build step or a layer. List independent deliverables
separately and never add epics the user did not ask for or the product does not need. Rules for epics:

- An epic is a user-visible outcome, never a layer. "Backend" and "Frontend" are not epics.
- E01 is Foundation: repo, tooling, CI, code generation (if any), auth skeleton. Everything else may depend on it.
- Prefer vertical slices that cross API + UI + data. Target 4 to 9 epics for an MVP; if more, group or defer.
- Each epic has: ID, outcome (one line), in scope, out of scope, depends on, UI impact (none / minor / major), risk (low / med / high), and 3 to 6 candidate stories as one-line titles only. Stories get written properly by `/opsx-epic-propose`.
- Order epics so dependencies point backwards only. Include a dependency list at the end; no cycles.
- Mark the MVP cut line explicitly.

**Strict output gate.** Run `scripts/check-epics.sh PRD.md`. If it reports problems, fix exactly those and run it
once more. If it still fails, stop and show the user the remaining errors instead of continuing; never hand over an
epic list that does not pass. (If the script is missing, check the same rules by hand: unique ids, all fields present,
dependencies only point backwards, no layer-named epics.)

Show the user the epic list (IDs, outcomes, dependencies) in the reply and ask for changes before generating the rest. A wrong epic split is expensive to undo; the other files are cheap.

## Step 4: Generate the rest (cheap by design)

Claude's tokens are the expensive ones, so Claude writes only what needs its judgement, and everything else is copied or deferred.

**Claude writes (after the epic split is accepted):**

| File | Notes |
|---|---|
| `AGENTS.md` (from `templates/AGENTS.md`) | Keep it short; it is read every session. Create `CLAUDE.md` as a symlink to it if absent. Fill the stack, commands (from real Makefile/package.json, else TODO), layout and constraints. |
| `openspec/config.yaml` | Keep `schema: spec-driven`. Add a short `context:` block (stack, constraints an agent cannot infer, pointers to `PRD.md`). Add one line pointing to the PRD's "Operating constraints for agents" section; do not copy the constraints (they live only in the PRD, and `oc-dispatch` puts them in each worker prompt). Do not paste the PRD into it. Keep the template's senior-dev routing commented out. |

**Copied as-is with `cp`, not filled in (no LLM tokens):**

| File | Source |
|---|---|
| `.harness/stack.json` | run `<harness clone>/scripts/stack.sh init <backend part> [<frontend part>]` from the project root. It also copies part-specific helper files (for example `scripts/export_openapi.py`) and prints the part's recommendations; relay them briefly, do not enforce them. Do not hand-write the file. |
| `api/openapi.yaml` | optional: only if the project defines its API with OpenAPI, copy `templates/openapi.yaml` and set only the title. No invented endpoints. Skip for other API styles. |
| `.opencode/agent/*.md` | `templates/opencode-agents/`. Leave `model:` unset; models come from OC_* env vars. |
| `docs/facts.md`, `docs/fact.example.json`, `scripts/{facts,check-epics,dispatch-stats,fix,gate,check-generated,oc}.sh`, `.claude/hooks/{fmt,guard-direct-edit,guard-archive}.sh`, `.claude/agents/{claude-implementer,closeout-clerk}.md` | harness copies. Do not edit them. |
| `docs/ARCHITECTURE.md`, `DESIGN.md`, `DOMAIN.md`, `SECURITY.md`, `TESTING.md` | `templates/`. Empty stubs. Do not fill them now. |

**Deferred:** a stub doc is filled when the first epic that needs it starts (for example DOMAIN.md and ARCHITECTURE.md
at E01/E02, DESIGN.md at the first UI epic, SECURITY.md before the first auth or data epic). Filling is mechanical
work from the PRD and the epic's specs: route it to a cheap model through `oc-dispatch` where possible, and use
Claude only for sections that need a decision. Never fill a stub from guesses; use `TODO(question)`.

`.env.example`: only variables the PRD or stack implies; no real values.

## Step 5: Consistency check

Before reporting, check (read only the files Claude wrote):
- Every epic ID in the PRD is spelled the same everywhere it appears.
- The stack in `AGENTS.md` equals the stack in the PRD.
- `openspec/config.yaml` and `AGENTS.md` point to the PRD's operating constraints and do not repeat them.
- The stack named in the PRD and `AGENTS.md` matches `.harness/stack.json`.
- Count the `TODO(question)` markers per file.

## Step 6: Report

Keep it short: files created (and any `.new` files) and which docs are deferred stubs, the epic list with dependency order, the open TODO count per file with the top 3 questions that block epics, and the next command: `/opsx-epic-propose` for E01. Do not describe each file's contents.
