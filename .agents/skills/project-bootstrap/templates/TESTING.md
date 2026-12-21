# Testing and definition of done

Read by `test-runner`, `spec-reviewer` and `task-breakdown`.

## Test layers

| Layer | Tool | Where | Written by |
|---|---|---|---|
| Unit (backend) | {{go test / pytest}} | next to code | senior-dev (TDD) |
| Unit (frontend) | {{vitest}} | next to code | senior-dev (TDD) |
| API / integration | {{}} | {{}} | senior-qa (high risk or cross-component only) |
| Acceptance (Gherkin scenarios) | {{}} | {{}} | senior-dev per scenario; senior-qa when Risk: high |
| E2E | {{playwright or none}} | {{}} | {{}} |

Every Gherkin scenario in a change's specs maps to at least one test. Name tests after the scenario.

## Test budget

A test earns its place only if it would fail when the behavior it covers breaks (the red run shows this). Per task: one test
per named scenario, plus at most 2 edge cases the spec lists. Do not test getters, pass-through code or implementation details,
and do not treat coverage or test count as value. By risk: low = the scenario tests only; standard = scenario tests plus the
named existing tests; high = adds senior-qa boundary tests.

## Gate commands (what `test-runner` runs)

Run `scripts/gate.sh`. It runs the gate list from `.harness/stack.json` (build, typecheck, tests, generated-code freshness),
skips what does not apply yet, and prints only failures. Add project-specific checks to that file's `gate` list.

## Definition of done: task

- [ ] New tests and the named existing tests pass; red run seen before green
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
