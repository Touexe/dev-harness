# Stack parts

A project's stack profile is `.harness/stack.json`, composed from one backend part and optionally a frontend part:

    ../dev-harness/scripts/stack.sh list
    ../dev-harness/scripts/stack.sh init backend-fastapi frontend-tanstack

Run it from the project root. The result is the project's own file: edit it freely (paths, extra gate checks, a
different linter). The scripts `fix.sh`, `gate.sh` and `check-contract.sh`, the git hooks and the `test-runner`
agent all read it, so no script hardcodes a language.

## Available parts

| Part | Kind | Contract mode | Tools |
|---|---|---|---|
| `backend-go` | backend | spec-first (`api/openapi.yaml`, oapi-codegen) | goimports, gofmt, go build/vet/test |
| `backend-fastapi` | backend | code-first (exported to `api/openapi.json`) | ruff, mypy (optional), pytest |
| `frontend-tanstack` | frontend | generates client types from the spec | biome, tsc, npm test |

**Contract modes.** Spec-first: the OpenAPI spec is written first by the strong model and server stubs are generated.
Code-first: the typed schemas and route signatures are the contract (the strong model writes them first, with empty
bodies) and the spec is exported from the app. Either way, generated and exported files are never hand-edited and
`scripts/check-contract.sh` fails when they are stale.

## Adding a stack

Copy the closest part to `stacks/<name>.json` and change it. Fields:

| Field | Meaning |
|---|---|
| `name`, `kind` | `kind` is `backend` or `frontend`; `init` allows one backend |
| `contract.mode` | `spec-first`, `code-first` (backend parts); omit for none |
| `contract.spec`, `contract.gen` | spec path, and the command that regenerates or exports everything |
| `contract.client_gen` | frontend parts: command that builds client types; `{spec}` is replaced by the spec path |
| `fix[]` | `{glob: [...], fix: "cmd {files}", check: "cmd {files}"}`; `fix` may write, `check` must not. Safe fixes only. |
| `gate[]` | `{name, cmd, when: [files that must exist], optional: true to skip if the tool is missing}` |
| `commands` | human-facing build, test and run commands, copied into `AGENTS.md` |
| `files[]` | `{from, to}` helper files copied into the project if absent (sources live in `stacks/files/`) |

Keep commands non-interactive and quiet on success. Only commands you have run yourself belong in a part; mark
anything unverified with a `note`.
