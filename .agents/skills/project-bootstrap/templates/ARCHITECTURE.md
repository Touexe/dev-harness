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

    {{api definition dir}}/  {{API spec or schemas, if the project has them}}
    {{backend dir}}/   {{backend, for example app/ for FastAPI or cmd/ internal/ for Go}}
    {{frontend dir}}/  {{frontend, for example web/}}
    openspec/       specs and changes
    docs/           these docs

## Data flow

{{Request path for the two or three most important flows, one line per hop.}}

## Interfaces and generated code

- Where the interfaces between parts (API, events, shared types) are defined: {{path}}. Written first by the strong model, then implemented against by cheap models.
- Generated files that are checked in: {{paths}}. Never hand-edited. Regeneration command: {{command}}; add it to the `gate` list in `.harness/stack.json` via `scripts/check-generated.sh`.

## Data and migrations

{{Datastore, schema ownership, migration tool and where migrations live.}}

## Deployment and environments

{{Where it runs, environments, config and secrets handling.}}

## Key decisions already made

One line each, link the ADR when it exists. New decisions are recorded as ADRs in OpenSpec changes, not here.

- {{decision}}
