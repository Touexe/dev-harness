# Schema instruction snippets

Paste into the `intent-driven` schema (openspec/schemas/intent-driven/schema.yaml), under the
`instruction:` of the named artifact. Not yet applied to or validated against a live OpenSpec CLI.

## design artifact

```
Skills: read the project's decision skills before writing this design.
Decision skills (visual direction, frontend architecture, API/package design)
are listed in AGENTS.md under "Skills". For each one that applies to this change:
- Record the resulting decisions in design.md under "Decisions", with a short reason.
- Write only decisions and their reasons. Do not copy skill text.
- Put any decision that is hard to reverse in an ADR.
For UI changes, record the visual direction here (colors, type, spacing, component
patterns). Later steps must not need to re-decide these.
For changes across a boundary, define the interface here in whatever form the project uses
(an API spec, typed schemas); generated files are never hand-written.
```

## tasks artifact

```
Skills: for each task, copy only the rules that apply to it into its Context line,
as 2 to 5 short bullets taken from design.md and the project's constraint skills
(language style, framework conventions). Add a pointer to the full skill file, but
do not require the implementer to read it. A task must be doable from its own text
plus the named files.
For UI changes, end the section with review tasks: audit, polish, accessibility check.
These are assigned to the strong model, not the cheap implementer.
Follow the task-breakdown skill for size, ordering and the task template.
```

## AGENTS.md "Skills" section

```
## Skills
Decision skills (read at design, by the strong model):
- Impeccable: visual direction for UI changes
- Frontend framework skills for your stack (for example TanStack: routing, data fetching, state)
- Backend design skills for your stack (package layout, API shape, error handling)

Constraint skills (distilled into task Context, not loaded by implementers):
- Language style and framework conventions for your stack, formatter and linter rules

Check skills (used at review):
- Impeccable audit and polish; review rules for your backend stack

Always-on conventions for implementers (keep under 20 lines):
- <your backend style rules>
- <your frontend conventions>
- Do not run formatters or linters; the harness does.
```

## apply instruction (keeps the main session from implementing)

Replaces the stock apply instruction in schema.yaml (already applied here). The orchestrating session dispatches
`senior-dev` and `senior-qa` tasks to cheap OpenCode models, runs `claude` tasks through the Sonnet
`claude-implementer` subagent, and is backed by `.claude/hooks/guard-direct-edit.sh`, which blocks direct edits to
code files. See the apply block in `openspec/schemas/intent-driven/schema.yaml` for the full text.
