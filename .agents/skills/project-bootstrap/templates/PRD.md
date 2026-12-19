# {{Product name}} PRD

Status: draft. Owner: {{owner}}. Last updated: {{date}}.
Unknowns are marked `TODO(question)`. Resolve them before proposing the epic they block.

## 1. Summary

{{One paragraph: who it is for, the problem, the outcome.}}

### Goals
- {{measurable goal}}

### Non-goals
- {{explicitly not doing}}

## 2. Users and roles

| Role | Who | Main jobs |
|---|---|---|
| {{role}} | {{description}} | {{jobs}} |

## 3. Stack and constraints

The stack table is the **initial intent**. Once E01 is archived, the ADRs in `adr/` are the record of technical
decisions (follow the Supersedes links); if the two disagree, the ADRs win and this table should be updated.

Stack profile (parts from `scripts/stack.sh list`, or custom): {{backend-fastapi + frontend-tanstack}}

| Area | Choice | Notes |
|---|---|---|
| Backend | {{language, framework}} | {{router, ORM}} |
| Frontend | {{framework, or none}} | {{UI kit}} |
| API | {{REST / GraphQL / RPC / none}} | {{how it is defined, for example an OpenAPI spec or typed schemas}} |
| Data | {{datastore}} | {{migrations tool}} |
| Auth | {{approach}} | |
| Hosting | {{where}} | |
| Tooling | {{formatters and linters}} | run by the harness (`scripts/fix.sh`), not by agents |

Constraints: {{compliance, data residency, offline, local-only models, team size, deadline}}

### Operating constraints for agents

Rules about what agents may and may not do in this project. Only constraints the owner actually stated;
never invented. Each must be self-contained: write the concrete target, never "the current service" or
"this repo". When unsure whether a rule allows or forbids, record it as `deny`.

| Type | Rule (self-contained) | Stated by (quote or source) |
|---|---|---|
| deny | {{e.g. "No schema migrations against the production database from any agent"}} | {{where the owner said it}} |
| allow | {{e.g. "Only change files under internal/billing and web/src/billing"}} | {{}} |

Delete the example rows if the owner stated no constraints.

## 4. Epics

MVP cut line: epics E01 to E{{nn}} are MVP. Later epics are phase 2.

Rules: an epic is a user-visible outcome, not a layer. Dependencies point backwards only.
Status is `planned`, `active`, `done`, `cut` or `deferred`. A `cut` or `deferred` epic stays in the list with a
`- **Reason:**` line (never delete it), and no live epic may depend on a cut one. Change status here first, then run
`/opsx-epic-replan`.
Stories below are one-line candidates; `/opsx-epic-propose` writes the real ones.

### E01 Foundation
- **Outcome:** repo, tooling, CI, code-generation pipeline (if any) and auth skeleton are in place so any later epic can start.
- **In scope:** {{}}
- **Out of scope:** {{}}
- **Depends on:** none
- **UI impact:** none | minor | major
- **Risk:** low | med | high
- **Status:** planned
- **Candidate stories:**
  - {{story title}}

### E02 {{Name}}
- **Outcome:** {{one line a user would recognise}}
- **In scope:** {{}}
- **Out of scope:** {{}}
- **Depends on:** E01
- **UI impact:** {{}}
- **Risk:** {{}}
- **Status:** planned
- **Candidate stories:**
  - {{story title}}

<!-- Repeat for each epic. Target 4 to 9 for an MVP. -->

### Dependency order

    E01 -> E02 -> E03
    E01 -> E04

## 5. Cross-cutting requirements

Epics refer to these instead of repeating them.

- **Security:** see docs/SECURITY.md.
- **Performance:** {{targets}}
- **Accessibility and i18n:** {{}}
- **Observability:** {{logging, metrics}}
- **Data retention and privacy:** {{}}

## 6. Success metrics

| Metric | Target | How measured |
|---|---|---|
| {{}} | {{}} | {{}} |

## 7. Risks and open questions

| # | Question or risk | Blocks | Owner |
|---|---|---|---|
| 1 | TODO(question): {{}} | E{{}} | {{}} |

## 8. Related docs

- docs/ARCHITECTURE.md, docs/DESIGN.md, docs/DOMAIN.md, docs/SECURITY.md, docs/TESTING.md
- the API definition, if the project has one (path in docs/ARCHITECTURE.md)
- adr/ (durable technical decisions, immutable; changed only by a superseding ADR)
- AGENTS.md (how agents work in this repo)
