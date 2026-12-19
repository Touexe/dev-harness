# Architecture

Derived from PRD.md. Mark each item **existing** or **proposed**. Unknowns: `TODO(question)`.

## System overview

{{Short prose plus a text diagram of the main components and how they talk.}}

    [Browser] -> [Frontend] -> [Go API] -> [Datastore]

## Modules and boundaries

| Module | Responsibility | May depend on | Must not depend on |
|---|---|---|---|
| {{}} | {{}} | {{}} | {{}} |

## Directory map

    api/            OpenAPI spec (source of truth for the contract)
    cmd/ internal/  Go backend  {{adjust}}
    web/            TanStack frontend  {{adjust}}
    openspec/       specs and changes
    docs/           these docs

## Data flow

{{Request path for the two or three most important flows, one line per hop.}}

## Contract and generated code

- Spec: `api/openapi.yaml`. Changed first, by the strong model, for any fullstack change.
- Generated: {{Go stubs path}}, {{TypeScript types path}}. Never hand-edited.
- Regeneration command: {{GEN_CMD}}

## Data and migrations

{{Datastore, schema ownership, migration tool and where migrations live.}}

## Deployment and environments

{{Where it runs, environments, config and secrets handling.}}

## Key decisions already made

One line each, link the ADR when it exists. New decisions are recorded as ADRs in OpenSpec changes, not here.

- {{decision}}
