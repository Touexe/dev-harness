#!/usr/bin/env bash
# scripts/scope-check.sh: a worker's changed files against its task's Files line.
. "$(dirname "$0")/lib.sh"
C=openspec/changes/c1

t "listed files, dir prefix, glob and own fact file are in scope"
run bash scripts/scope-check.sh $C 1.1 src/add.js src/add.test.js src/fixtures/a/b.json src/x.snap $C/facts/1.1.json
expect_rc 0
expect_out "5 files, 0 out of scope"

t "tasks.md, another task's fact file and a lockfile are out of scope"
run bash scripts/scope-check.sh $C 1.1 src/add.js $C/tasks.md $C/facts/1.2.json go.sum
expect_rc 1
expect_out "OUT OF SCOPE 1.1: $C/tasks.md"
expect_out "OUT OF SCOPE 1.1: $C/facts/1.2.json"
expect_out "OUT OF SCOPE 1.1: go.sum"
expect_no "OUT OF SCOPE 1.1: src/add.js"

t "a glob does not match a different extension"
run bash scripts/scope-check.sh $C 1.1 src/x.snapshot
expect_rc 1

t "Files: none allows only the task's fact file"
run bash scripts/scope-check.sh $C 1.2 $C/facts/1.2.json
expect_rc 0
expect_no "names no paths"
run bash scripts/scope-check.sh $C 1.2 $C/facts/1.2.json src/add.js
expect_rc 1
expect_out "OUT OF SCOPE 1.2: src/add.js"

t "without backticks, listed paths are used and their folder is not opened up"
run bash scripts/scope-check.sh $C 1.3 src/other.js src/b.js
expect_rc 0
run bash scripts/scope-check.sh $C 1.3 src/c.js
expect_rc 1
expect_out "OUT OF SCOPE 1.3: src/c.js"

t "unknown task is a usage error"
run bash scripts/scope-check.sh $C 9.9 src/add.js
expect_rc 2
expect_out "task 9.9 not found"

t "change dir given as ./path/ still allows the fact file"
run bash scripts/scope-check.sh ./$C/ 1.2 $C/facts/1.2.json
expect_rc 0

t ".harness/scope.json allow globs"
mkdir -p .harness
echo '{"allow": ["gen/*.ts"]}' > .harness/scope.json
run bash scripts/scope-check.sh $C 1.2 gen/client.ts
expect_rc 0
run bash scripts/scope-check.sh $C 1.2 other/client.ts
expect_rc 1

t "with no file arguments it checks the working tree (modified and untracked)"
echo y >> src/add.js
echo z > stray.txt
run bash scripts/scope-check.sh $C 1.1
expect_rc 1
expect_out "OUT OF SCOPE 1.1: stray.txt"
expect_out "2 files, 1 out of scope"

done_tests
