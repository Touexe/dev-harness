# epic-intent-driven

Combines two OpenSpec community schemas:

- `epic-intent-driven` (from IvanFeric/openspec-epic-driven): plans an initiative as
  `vision -> roadmap -> stories`. No apply phase.
- `intent-driven` (from intent-driven-dev/openspec-schemas, bundled unchanged):
  delivers each story as `proposal -> specs/design -> adr -> tasks`.

Changes from the original epic-driven bundle:
- Schema renamed to `epic-intent-driven`.
- The companion skill, adapters and schema text now create and check children with
  `intent-driven` instead of `spec-driven`.
- Stories gain an optional **ADR impact** field that feeds the child's design/adr steps.

## Install
1. Copy `openspec/schemas/epic-intent-driven/` and `openspec/schemas/intent-driven/` into your project's `openspec/schemas/`.
2. Copy `.agents/skills/openspec-epic-management/` (and `.github/skills/...` if you use Copilot), plus the `.cursor/commands/opsx-epic-*.md` or `.github/prompts/opsx-epic-*.prompt.md` files.
3. Copy the skills listed in `openspec/schemas/intent-driven/skills.txt` from intent-driven-dev/skills.
4. Validate: `openspec schema validate epic-intent-driven` and `openspec schema validate intent-driven`.

Leave the project default in `openspec/config.yaml` alone. The epic and every child are
created with an explicit `--schema`.

## Use
- Epic: `/opsx-epic-propose <name>` (creates it with `--schema epic-intent-driven`).
- Next story: `/opsx-epic-next`, which plans the child with `--schema intent-driven`.
- After archiving a child: `/opsx-epic-sync` ticks the story checkbox.

Not yet run against a live OpenSpec CLI. Validate before relying on it.
