---
name: grill-me
description: Interview the user one question at a time until every open question and open decision in a plan is settled, then write the answers back. Use when a design.md has Open Questions, a PRD or doc has TODO(question) markers, a decision has no clear winner, or the user says "grill me" or wants a plan stress-tested.
license: MIT
---

# Grill me

Settle what is undecided before anyone builds on it. The user decides; you prepare each question so deciding is quick.

## 1. Collect

Read the target: the change folder or doc the user named, else the active change, else `PRD.md`. List:

- entries under `## Open Questions` in design.md
- `TODO(question)` markers in the target (for an epic: only those that block it)
- decisions with no reason, no rejected alternative, or two artifacts that disagree
- error, empty, permission and concurrency cases the specs leave unsaid

When the user asked to be grilled on a plan, also walk each branch of its decision tree and question the choices already made.

Order by dependency: a question whose answer changes or removes others goes first. Tell the user how many there are.

## 2. Answer what the repo can answer

Check the code, specs, in-force ADRs, `PRD.md` and `docs/` first. If they settle a question, do not ask it: record the
answer with its `path:line`. A claim about existing code that needs a longer look is an assumption, not a question: move
it to `## Assumptions`.

## 3. Ask the rest

One question at a time, with AskUserQuestion when it is available. Each question:

- stands on its own: what is undecided, and what depends on it
- has 2 to 4 concrete options with their consequence, your recommendation first and why
- is about one decision

Use each answer to drop or reshape the remaining questions. If an answer contradicts a spec, an ADR or an earlier answer,
say so and ask which one holds. Stop when nothing is open or the user says stop.

Never answer for the user. If you cannot ask (a headless run) or they do not know yet, the question stays open. They may
defer one only if nothing in this change depends on it.

## 4. Write back

Record each answer when it is given, so an interrupted session loses nothing:

| Answer is about | Goes to |
|---|---|
| technical choice | design.md `## Decisions`: the choice, the reason, what lost, `(user, YYYY-MM-DD)` |
| observable behavior | a scenario in the change's spec |
| scope, epics or operating constraints | `PRD.md` |
| a term | `docs/DOMAIN.md` |
| replacing an in-force ADR | design.md `## Decisions`; the adr step writes the superseding ADR |

Then remove the question or the `TODO(question)` marker. In design.md, a deferred question stays as
`- Q2: <question>. Blocks: none. Deferred: <reason>`; when nothing is left, write `None`.

If tasks.md exists, fix the tasks the answers affect, then run `bash scripts/plan-check.sh <change-dir>`.
Do not write code or start a dispatch.

Finish with a short list: decided, deferred, still open.
