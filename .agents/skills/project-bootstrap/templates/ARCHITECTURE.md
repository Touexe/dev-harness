# Architecture

Derived from PRD.md. Mark each item **existing** or **proposed**. Unknowns: `TODO(question)`.

## System overview

{{Short prose plus a text diagram of the main components and how they talk.}}

    [Browser] -> [Frontend] -> [API] -> [Datastore]

## Modules and boundaries

| Module | Responsibility | May depend on | Must not depend on |
|---|---|---|---|
| {{}} | {{}} | {{}} | {{}} |

## Directory map

    api/            OpenAPI spec (checked in; see contract mode below)
    {{backend dir}}/   {{backend, for example app/ for FastAPI or cmd/ internal/ for Go}}
    {{frontend dir}}/  {{frontend, for example web/}}
    openspec/       specs and changes
    docs/           these docs

## Data flow

{{Request path for the two or three most important flows, one line per hop.}}

## Contract and generated code

- Mode: {{spec-first | code-first}} (`contract.mode` in `.harness/stack.json`).
- Spec-first: the spec is changed first, by the strong model. Code-first: the typed schemas and route signatures are written first by the strong model, and the spec is exported from them.
- Generated: {{exported spec, server stubs, client types paths}}. Never hand-edited.
- Regeneration command: {{GEN_CMD}}

## Data and migrations

{{Datastore, schema ownership, migration tool and where migrations live.}}

## Deployment and environments

{{Where it runs, environments, config and secrets handling.}}

## Key decisions already made

One line each, link the ADR when it exists. New decisions are recorded as ADRs in OpenSpec changes, not here.

- {{decision}}
