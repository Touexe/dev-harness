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

Check which of these already exist: `PRD.md`, `AGENTS.md`, `CLAUDE.md`, `docs/`, `api/openapi.yaml`, `.opencode/agent/`, `openspec/config.yaml`, `go.mod`, `package.json`. Existing code is evidence: read manifests and the top-level layout so the stack question can be answered by confirming, not asking.

## Step 2: Interview

Ask at most one round with AskUserQuestion (max 4 questions), then one free-text follow-up only if the product is still unclear. Cover:

1. **Product**: one or two sentences, who uses it, what outcome they get. Free text.
2. **Stack**: default is Go backend + TanStack (Start or Router/Query) frontend, OpenAPI contract-first, Biome. Offer to confirm or replace. Also hosting and datastore.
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
- E01 is Foundation: repo, tooling, CI, contract pipeline, auth skeleton. Everything else may depend on it.
- Prefer vertical slices that cross API + UI + data. Target 4 to 9 epics for an MVP; if more, group or defer.
- Each epic has: ID, outcome (one line), in scope, out of scope, depends on, UI impact (none / minor / major), risk (low / med / high), and 3 to 6 candidate stories as one-line titles only. Stories get written properly by `/opsx-epic-propose`.
- Order epics so dependencies point backwards only. Include a dependency list at the end; no cycles.
- Mark the MVP cut line explicitly.

**Strict output gate.** Run `scripts/check-epics.sh PRD.md`. If it reports problems, fix exactly those and run it
once more. If it still fails, stop and show the user the remaining errors instead of continuing; never hand over an
epic list that does not pass. (If the script is missing, check the same rules by hand: unique ids, all fields present,
dependencies only point backwards, no layer-named epics.)

Show the user the epic list (IDs, outcomes, dependencies) in the reply and ask for changes before generating the rest. The other docs are cheap to regenerate; a wrong epic split is not.

## Step 4: Generate the rest

After the epic split is accepted, write these from templates, filling only what the PRD and interview support:

| File | Template | Notes |
|---|---|---|
| `AGENTS.md` | `templates/AGENTS.md` | Includes the routing and formatting rules. Create `CLAUDE.md` as a symlink to it if absent. Fill the commands table from real files (Makefile, package.json), else TODO. |
| `docs/ARCHITECTURE.md` | `templates/ARCHITECTURE.md` | Modules, boundaries, data flow, directory map. Mark proposed vs existing. |
| `docs/DESIGN.md` | `templates/DESIGN.md` | Visual direction. If the product has no UI, say so and keep it to one line. |
| `docs/DOMAIN.md` | `templates/DOMAIN.md` | Entities, roles, glossary. Terms must match the PRD exactly. |
| `docs/SECURITY.md` | `templates/SECURITY.md` | Trust boundaries, authn/authz, data classification, threats worth reviewing. |
| `docs/TESTING.md` | `templates/TESTING.md` | Definition of done, test layers, what test-runner runs. |
| `api/openapi.yaml` | `templates/openapi.yaml` | Skeleton only: info, servers, health endpoint, error schema, auth scheme. No invented endpoints. |
| `.opencode/agent/*.md` | `templates/opencode-agents/` | senior-dev, senior-qa, adversarial-reviewer. Leave `model:` unset; models come from OC_* env vars. |
| `docs/facts.md`, `docs/fact.example.json`, `scripts/facts.sh`, `scripts/check-epics.sh` | harness copies | Worker fact protocol and its validator. Do not edit them. |
| `.env.example` | none | Only variables the PRD or stack implies; no real values. |

Then edit `openspec/config.yaml`: keep `schema: spec-driven`, and add a short `context:` block (stack, constraints an agent cannot infer, pointers to `PRD.md` and `docs/`). Copy the operating constraints into it verbatim as a "Constraints" list (`deny:` / `allow:` lines), and into `AGENTS.md` under Conventions, so every later prompt carries them. Do not paste the PRD into it. Keep the template's senior-dev routing commented out.

## Step 5: Consistency pass

Before reporting, check and fix:
- Every epic ID in PRD is spelled the same everywhere it appears.
- Domain terms in DOMAIN.md, DESIGN.md and ARCHITECTURE.md match PRD wording.
- Stack named in AGENTS.md equals the stack in PRD and ARCHITECTURE.
- No file references a path that the other docs do not define.
- Operating constraints in the PRD, `openspec/config.yaml` and `AGENTS.md` are word-for-word identical.
- Count the `TODO(question)` markers per file.

## Step 6: Report

Keep it short: files created (and any `.new` files), the epic list with dependency order, the open TODO count per file with the top 3 questions that block epics, and the next command: `/opsx-epic-propose` for E01. Do not describe each file's contents.
