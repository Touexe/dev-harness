---
name: task-breakdown
description: Break an OpenSpec change into small, self-contained tasks.md items that cheap models (GLM/DeepSeek flash via OpenCode) can implement without design decisions. Use when generating or revising tasks.md, or when a task fails twice and needs splitting.
---

# Task breakdown for cheap implementers

Goal: every task can be finished by a flash model in one run, with no design decisions left to make.

## Inputs
Read the change folder first: proposal (note its `Risk:` line), specs (Gherkin), design, ADRs. Do not invent behavior that is not in them. If something needed is missing, list it as an open question and stop; do not guess.

## Size rules
Prefer fewer, bigger tasks: each one costs a commit, a cold worker start and a gate run.

A task is the right size when ALL are true:
- Covers one behavior, or closely related ones: up to 5 Gherkin scenarios
- Touches up to 6 files, all named by exact path
- Fits one OpenCode run (roughly 10 to 30 minutes of agent work)
- Has a check the agent can run itself (named tests pass)
- Leaves the repo committable

Split a task if: it touches more than one layer (schema, API, UI), it needs a choice between approaches, names, or data shapes, or its title is vague ("implement auth").

Merge tasks if: one is a trivial edit (rename, one-line change), two always break unless done together, or they are small, in the same layer, and share files or one only exists to serve the other (a UI primitive and the screen that uses it).

Never merge auth, permissions, data migrations or API contracts into other work: they stay their own tasks.

## Ordering
1. Interfaces, types, schema, and shared contracts first (for work across a boundary such as frontend/backend: the interface definition, plus any generated stubs or client types). These are done by the strong model (Sonnet or Opus), not delegated.
1a. Assumption checks: for each design.md `## Assumptions` entry with dependents, one `Verify A<n>: <claim>` task (Agent: senior-dev, Spec: `n/a (assumption A<n>)`, Files: none, Done when: the command from the entry, result recorded in the fact file). Every dependent task lists it under Depends on.
2. Per behavior: one senior-dev task that writes the scenario tests and the implementation together. Use senior-qa only when the proposal says `Risk: high`, or for tests that span components.
3. Wiring and integration last, as its own task.
4. Mark dependencies explicitly ("depends on 1.2").

## Task template
Every task in tasks.md uses this shape:

```
- [ ] N.M <imperative title>
  Agent: senior-qa | senior-dev | claude (strong model)
  Spec: <path to feature file> scenarios: "<name>", "<name>"
  Files: <every path to create or change, each in backticks; `dir/` allows all under it; `none` for read-only>
  Context: <2 to 5 bullets: interfaces or types it must use (with paths), plus the
           rules from design.md and constraint skills that apply to this task>
  Done when: <new scenario tests pass> and <1 to 3 existing tests covering the touched files still pass, found by grepping the file names; or "no existing tests cover these files">; no other files change
  Depends on: <task ids or none>
```

## Rules
- Tests: one per named scenario plus at most 2 edge cases the spec lists, each able to fail. No tests of getters, pass-through code or internals.
- Never leave a design decision inside a task. Make the decision in design.md or an ADR first.
- Tasks must not rely on chat history. Everything needed is in the task text or in files it points to.
- Mark tasks as `claude` (not delegated) when they are architectural, security-sensitive, or cross-cutting.
- Do not exceed about 8 tasks per section. If more, the change is too big: propose splitting it into two changes.
- Implementers do not run formatters or linters; the harness does. They run only the tests named in the task.
- Files is enforced: after each run `scripts/scope-check.sh` flags any changed file not on the line, so list the test files, fixtures and regenerated files the task produces.
- In a `TIER: LIGHT` change (cheapest worker), avoid `claude` tasks: needing a new contract or type means the design should be FULL.
- Small fixes (about under one session) skip this entirely.

## Plan check before finishing
Run `bash scripts/plan-check.sh <change-dir>` and fix every ERROR (bad Done when commands, missing scripts, unknown scenarios, broken Depends on). Then, by reading: confirm every locked signature in design.md or an ADR can support the mechanism the design describes; make sure error-case outcomes are in the spec; write out any fixture or message string a test compares against instead of leaving it to the implementer.

## Self-check before finishing
For each task ask: could a model that sees only this task and the files it names finish it without asking me anything? If no, split it or add the missing context. End with a short list of any open questions.

## When a task fails twice
Do not retry the same prompt. Split it into smaller tasks, or add the missing context, or take it over on the strong model.
