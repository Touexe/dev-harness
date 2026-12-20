# Testing and definition of done

Read by `test-runner`, `spec-reviewer` and `task-breakdown`.

## Test layers

| Layer | Tool | Where | Written by |
|---|---|---|---|
| Unit (backend) | {{go test / pytest}} | next to code | senior-dev (TDD) |
| Unit (frontend) | {{vitest}} | next to code | senior-dev (TDD) |
| API / integration | {{}} | {{}} | senior-qa |
| Acceptance (Gherkin scenarios) | {{}} | {{}} | senior-qa |
| E2E | {{playwright or none}} | {{}} | {{}} |

Every Gherkin scenario in a change's specs maps to at least one test. Name tests after the scenario.

## Gate commands (what `test-runner` runs)

Run `scripts/gate.sh`. It runs the gate list from `.harness/stack.json` (build, typecheck, tests, generated-code freshness),
skips what does not apply yet, and prints only failures. Add project-specific checks to that file's `gate` list.

## Definition of done: task

- [ ] Named tests pass; red run seen before green
- [ ] Only the files named in the task changed
- [ ] `fix.sh` reports clean
- [ ] Repo is committable

## Definition of done: change

- [ ] All tasks done and gate commands pass
- [ ] `spec-reviewer` reports PASS
- [ ] `security-reviewer` run once, findings resolved or recorded
- [ ] UI review tasks done for changes with UI impact
- [ ] Ready to archive

## Fixtures and data

{{Seed data, factories, test database approach.}}
