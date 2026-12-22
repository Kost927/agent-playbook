#!/usr/bin/env bash
# Fixture tests for scripts/check-tests-diff.sh: each case builds a small git history and checks the report.
set -uo pipefail

playbook_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
checker="$playbook_root/scripts/check-tests-diff.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

repo() {
  rm -rf "$work/r"
  mkdir -p "$work/r/src" "$work/r/tests"
  git -C "$work/r" init -q
  git -C "$work/r" config user.email fixture@example.invalid
  git -C "$work/r" config user.name fixture
  printf 'def add(a, b):\n    return a + b\n# skip nothing here\n' > "$work/r/src/calc.py"
  printf 'from calc import add\n\ndef test_add():\n    assert add(1, 2) == 3\n    assert add(0, 0) == 0\n\ndef test_add_negative():\n    assert add(-1, 1) == 0\n' > "$work/r/tests/test_calc.py"
  git -C "$work/r" add -A && git -C "$work/r" commit -q -m base
  base="$(git -C "$work/r" rev-parse HEAD)"
}

commit() { git -C "$work/r" add -A && git -C "$work/r" commit -q -m change; }

expect() {
  local code="$1" needle="$2" name="$3"
  shift 3
  local output actual
  output="$(cd / && "$checker" --repo "$work/r" "$@" 2>&1)"; actual=$?
  if [[ "$actual" != "$code" ]] || [[ -n "$needle" && "$output" != *"$needle"* ]]; then
    echo "check-tests-diff case '$name': expected exit $code with '$needle', got $actual:" >&2
    echo "$output" >&2
    failures=$((failures + 1))
  fi
}

# change <expected code> <needle> <file> <before> <after> [name]: one file changed since the base.
change() {
  repo; mkdir -p "$(dirname "$work/r/$3")"; printf '%b' "$4" > "$work/r/$3"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
  printf '%b' "$5" > "$work/r/$3"; commit; expect "$1" "$2" "${6:-$3: $5}" "$base2"
}

history_cases() {
repo; printf 'def sub(a, b):\n    return a - b\n' >> "$work/r/src/calc.py"; commit
expect 0 "No suspicious test changes" "clean production change" "$base"

repo; git -C "$work/r" rm -q tests/test_calc.py; commit
expect 1 "deleted-test-file: tests/test_calc.py" "deleted test file" "$base"

repo; git -C "$work/r" mv tests/test_calc.py tests/test_arith.py; commit
expect 0 "No suspicious test changes" "renamed test file" "$base"

repo; python3 - "$work/r/tests/test_calc.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace("\ndef test_add_negative():\n    assert add(-1, 1) == 0\n", "\n")
s = s.replace("    assert add(0, 0) == 0\n", "    assert add(0, 0) == 0\n    assert add(2, 2) == 4\n    assert add(3, 3) == 6\n")
open(p, "w").write(s)
PY
commit
expect 1 "removed-test: tests/test_calc.py" "removed test definition despite more assertions" "$base"

repo; python3 - "$work/r/tests/test_calc.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace("def test_add_negative():", "@pytest.mark.skip\ndef test_add_negative():")
open(p, "w").write(s)
PY
commit
expect 1 "skip-marker: tests/test_calc.py" "added skip marker" "$base"

repo; printf '# skip this optimisation for now\n' >> "$work/r/src/calc.py"; commit
expect 0 "No suspicious test changes" "skip word in production file" "$base"

repo; python3 - "$work/r/tests/test_calc.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace("    assert add(0, 0) == 0\n", "")
open(p, "w").write(s)
PY
commit
expect 1 "fewer-assertions: tests/test_calc.py" "fewer assertions" "$base"

repo; printf '\ndef test_add_big():\n    assert add(10, 10) == 20\n' >> "$work/r/tests/test_calc.py"; commit
tests_commit="$(git -C "$work/r" rev-parse HEAD)"
sed -i.bak 's/== 20/== 21/' "$work/r/tests/test_calc.py"; rm "$work/r/tests/test_calc.py.bak"; printf 'x = 1\n' >> "$work/r/src/calc.py"; commit
expect 1 "changed-after-tests-commit: tests/test_calc.py" "test edited after tests commit" "$base" --tests-commit "$tests_commit"

repo; printf 'x = 1\n' >> "$work/r/src/calc.py"; commit
git -C "$work/r" checkout -q -b other "$base"; printf 'y = 2\n' >> "$work/r/src/calc.py"; commit
other="$(git -C "$work/r" rev-parse HEAD)"; git -C "$work/r" checkout -q -
expect 2 "not an ancestor" "non-ancestor tests commit" "$base" --tests-commit "$other"

repo; printf '\ndef test_add_big():\n    assert add(10, 10) == 20\n    assert add(5, 5) == 10\n' >> "$work/r/tests/test_calc.py"; commit
tests_commit="$(git -C "$work/r" rev-parse HEAD)"
git -C "$work/r" mv tests/test_calc.py tests/test_arithmetic.py
python3 - "$work/r/tests/test_arithmetic.py" <<'PY2'
import sys
p = sys.argv[1]
s = open(p).read().replace("    assert add(5, 5) == 10\n", "")
open(p, "w").write(s)
PY2
commit
expect 1 "agreed-test-removed-or-renamed: tests/test_calc.py" "agreed test renamed and weakened" "$base" --tests-commit "$tests_commit"
}

setting_cases() {
repo; mkdir -p "$work/r/helpers"; git -C "$work/r" mv tests/test_calc.py helpers/calc_checks.py; commit
expect 1 "moved-out-of-tests: tests/test_calc.py -> helpers/calc_checks.py" "test moved to non-test path" "$base"

repo; git -C "$work/r" checkout -q -b feature; printf 'x = 1\n' >> "$work/r/src/calc.py"; commit
git -C "$work/r" checkout -q -; printf 'def test_main_only():\n    assert True\n' > "$work/r/tests/test_main.py"; commit
main_head="$(git -C "$work/r" rev-parse HEAD)"; git -C "$work/r" checkout -q feature
expect 0 "No suspicious test changes" "branch behind base uses merge-base" "$main_head"

repo; printf '\ndef test_counts():\n    skipped_count = 0\n    assert skipped_count == 0\n' >> "$work/r/tests/test_calc.py"; commit
expect 0 "No suspicious test changes" "skip inside identifier" "$base"

repo; printf 'const ok = /a/.test("a");\nexpect(ok).toBe(true);\n' > "$work/r/tests/re.test.js"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
printf 'const ok = /b/.test("b");\nexpect(ok).toBe(true);\n' > "$work/r/tests/re.test.js"; commit
expect 0 "No suspicious test changes" "regex .test( is not a test definition" "$base2"

repo; printf 'import pytest\n' > "$work/r/tests/conftest.py"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
printf 'import pytest\ndef pytest_collection_modifyitems(items):\n    items.clear()\n' > "$work/r/tests/conftest.py"; commit
expect 1 "test-config-changed: tests/conftest.py" "test configuration changed" "$base2"

repo; printf 'def test_unicode():\n    assert 1 == 1\n' > "$work/r/tests/test_é x.py"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
printf 'def test_unicode():\n    pass\n' > "$work/r/tests/test_é x.py"; commit
expect 1 "fewer-assertions: tests/test_é x.py" "non-ASCII test path" "$base2"

repo; printf 'def test_pair():\n    assert add(1, 1) == 2; assert add(2, 2) == 4\n' > "$work/r/tests/test_pair.py"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
printf 'def test_pair():\n    assert add(1, 1) == 2\n' > "$work/r/tests/test_pair.py"; commit
expect 1 "fewer-assertions: tests/test_pair.py" "two assertions on one line reduced to one" "$base2"

gut() { printf 'def test_add():\n    pass\n' > "$1"; commit; }
repo; mkdir -p "$work/r/pkg/tests"; cp "$work/r/tests/test_calc.py" "$work/r/pkg/tests/test_calc.py"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
gut "$work/r/pkg/tests/test_calc.py"
output="$(cd / && "$checker" --repo "$work/r/pkg" "$base2" 2>&1)"; actual=$?
[[ "$actual" == 1 && "$output" == *"removed-test: pkg/tests/test_calc.py"* ]] || { echo "check-tests-diff case 'repo is a subdirectory': got $actual: $output" >&2; failures=$((failures + 1)); }

repo; printf 'tests/** -diff\n' > "$work/r/.gitattributes"; gut "$work/r/tests/test_calc.py"
expect 1 "removed-test: tests/test_calc.py" "gitattributes cannot hide a test change" "$base"

repo; git -C "$work/r" config color.ui always; gut "$work/r/tests/test_calc.py"
expect 1 "removed-test: tests/test_calc.py" "forced colour" "$base"

repo; printf '#!/bin/sh\ntouch "%s/EXTDIFF"\n' "$work" > "$work/ext.sh"; chmod +x "$work/ext.sh"; git -C "$work/r" config diff.external "$work/ext.sh"
gut "$work/r/tests/test_calc.py"; expect 1 "removed-test: tests/test_calc.py" "external diff program" "$base"
[[ ! -e "$work/EXTDIFF" ]] || { echo "check-tests-diff case 'external diff program': it was executed" >&2; failures=$((failures + 1)); }

repo; mkdir -p "$work/r/tests/[id]"; cp "$work/r/tests/test_calc.py" "$work/r/tests/[id]/test_x.py"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"
gut "$work/r/tests/[id]/test_x.py"; expect 1 "removed-test: tests/[id]/test_x.py" "brackets in a path" "$base2"

repo; expect 2 "usage" "missing --tests-commit value" "$base" --tests-commit
}

skip_cases() {
change 1 removed-test tests/test_a.py 'def test_a():\n    assert f() == 3\n' '# def test_a():\n#     assert f() == 3\n' "commented-out Python test"
change 1 removed-test tests/a.test.js 'test("a", () => {\n  expect(f()).toBe(3);\n});\n' '// test("a", () => {\n//   expect(f()).toBe(3);\n// });\n' "commented-out JS test"
change 0 "No suspicious" tests/test_a.py 'def test_a():\n    assert f() == 3\n' '# why this test exists; skip() is not used\ndef test_a():\n    assert f() == 3\n' "a new comment is fine"
while IFS='|' read -r file before after; do change 1 skip-marker "$file" "$before" "$after"; done <<'CASES'
tests/test_a.py|class T:\n    def test_a(self):\n        f()\n|class T:\n    def test_a(self):\n        self.skipTest("x")\n        f()\n
tests/ATest.php|<?php\nfunction t() { f(); }\n|<?php\nfunction t() { $this->markTestSkipped(); f(); }\n
tests/a_test.rb|f\n|skip 'later'\nf\n
spec/a_spec.rb|it 'a' do\nend\n|xit 'a' do\nend\n
tests/a.test.js|test("a", () => {});\n|test("a", { skip: true }, () => {});\n
tests/b.test.js|test("a", () => {});\n|test("a", { todo: true }, () => {});\n
tests/c.test.js|test("a", () => {});\n|test.todo("a", () => {});\n
tests/d.test.js|test("a", () => {});\n|test.only("a", () => {});\n
tests/e.test.js|it("a", () => {});\n|fit("a", () => {});\n
src/ATest.java|@Test void a() {}\n|@Disabled @Test void a() {}\n
src/BTest.java|@Test void a() {}\n|@Ignore @Test void a() {}\n
tests/a_test.go|func TestA(t *testing.T) {}\n|func TestA(t *testing.T) { t.Skip() }\n
Tests/AppTests/Login.swift|func testA() {}\n|func testA() throws { throw XCTSkip("x") }\n
CASES
}

removal_cases() {
while IFS='|' read -r file before after; do change 1 removed-test "$file" "$before" "$after"; done <<'CASES'
e2e/login.ts|test("a", () => {});\n|x();\n
cypress/e2e/login.cy.ts|it("a", () => {});\n|x();\n
x/foo-test.js|it("a", () => {});\n|x();\n
src/foo_unittest.cc|TEST(A, B) {}\n|x\n
Tests/AppTests/Login.swift|func testA() {}\n|x\n
App.Tests/UserShould.cs|[Fact]\nvoid A() {}\n|void A() {}\n
app/tests.py|def test_a():\n    f()\n|f()\n
pkg/a_test.go|func TestA(t *testing.T) {}\n|x\n
src/ATest.java|@Test\nvoid a() {}\n|void a() {}\n
tests/te"st.py|def test_a():\n    f()\n|f()\n
src/lib.rs|fn f() {}\n#[cfg(test)]\nmod t {\n#[test]\nfn a() { assert!(true); }\n}\n|fn f() {}\n#[cfg(test)]\nmod t {\n}\n
CASES
}

config_cases() {
change 1 fewer-assertions tests/a.test.js 'test("a", () => {\n  expect(1).toBe(1);\n});\n' 'test("a", () => {\n});\n' "removed expect"
while IFS='|' read -r file before after; do change 1 test-config-changed "$file" "$before" "$after"; done <<'CASES'
jest.config.js|module.exports = {};\n|module.exports = { testMatch: [] };\n
vitest.config.ts|export default {};\n|export default { x: 1 };\n
playwright.config.ts|export default {};\n|export default { x: 1 };\n
cypress.config.js|x\n|y\n
pyproject.toml|[tool.pytest.ini_options]\naddopts = "-q"\n|[tool.pytest.ini_options]\naddopts = "-q -k nothing"\n
package.json|{"scripts":{"test":"jest"}}\n|{"scripts":{"test":"true"}}\n
CASES
change 0 "No suspicious" pyproject.toml '[project]\nversion = "1"\n' '[project]\nversion = "2"\n' "ordinary pyproject change"
change 0 "No suspicious" package.json '{"scripts":{"test":"jest"},"version":"1"}\n' '{"scripts":{"test":"jest","test:e2e":"x"},"version":"2"}\n' "a new test script is fine"
change 0 "No suspicious" src/latest/run.py 'def check():\n    assert x\n' 'def check():\n    return x\n' "production code is not a test"
}

agreed_cases() {
repo; rm "$work/r/tests/test_calc.py"; ln -s ../src/calc.py "$work/r/tests/test_calc.py"; commit
expect 1 "test-replaced: tests/test_calc.py" "test file replaced by a symlink" "$base"

repo; git -C "$work/r" mv tests/test_calc.py tests/test_two.py; sed -i.bak '/add(0, 0)/d' "$work/r/tests/test_two.py"; rm "$work/r/tests/test_two.py.bak"; commit
expect 1 "fewer-assertions: tests/test_two.py" "renamed and weakened" "$base"

repo; printf '\ndef test_big():\n    assert add(9, 9) == 18\n    assert add(8, 8) == 16\n' >> "$work/r/tests/test_calc.py"; commit; tests_commit="$(git -C "$work/r" rev-parse HEAD)"
sed -i.bak '/add(8, 8)/d' "$work/r/tests/test_calc.py"; rm "$work/r/tests/test_calc.py.bak"; commit
expect 1 "after tests commit, fewer-assertions: tests/test_calc.py" "details after the tests commit" "$base" --tests-commit "$tests_commit"

# Files the tests commit put tests into are agreed tests wherever they live.
repo; mkdir -p "$work/r/checks"; printf 'def test_odd_place():\n    assert True\n' > "$work/r/checks/verify.py"; commit; tests_commit="$(git -C "$work/r" rev-parse HEAD)"
printf 'x = 1\n' > "$work/r/checks/verify.py"; commit
expect 1 "removed-test: checks/verify.py" "agreed test in an unusual path" "$base" --tests-commit "$tests_commit"

# Test edits that came with a merge of the base branch are not this task's.
repo; trunk="$(git -C "$work/r" symbolic-ref --short HEAD)"; printf 'def test_other():\n    assert 1\n    assert 2\n' > "$work/r/tests/test_other.py"; commit
git -C "$work/r" checkout -q -b feature; printf 'def test_new():\n    assert 1\n' > "$work/r/tests/test_new.py"; commit; tests_commit="$(git -C "$work/r" rev-parse HEAD)"
git -C "$work/r" checkout -q "$trunk"; printf 'def test_other():\n    assert 1\n' > "$work/r/tests/test_other.py"; commit
git -C "$work/r" checkout -q feature; git -C "$work/r" merge -q --no-edit "$trunk"
expect 0 "No suspicious" "base branch merged after the tests commit" "$trunk" --tests-commit "$tests_commit"

repo; printf '#!/bin/sh\ntouch "%s/RAN"\ncat "$1"\n' "$work" > "$work/conv.sh"; chmod +x "$work/conv.sh"
git -C "$work/r" config diff.x.textconv "$work/conv.sh"; git -C "$work/r" config core.fsmonitor "$work/conv.sh"; git -C "$work/r" config diff.noprefix true
printf 'tests/** diff=x\n' > "$work/r/.gitattributes"; printf 'def test_add():\n    pass\n' > "$work/r/tests/test_calc.py"
git -C "$work/r" -c core.fsmonitor=false add -A; git -C "$work/r" -c core.fsmonitor=false commit -q -m change; rm -f "$work/RAN"
expect 1 "removed-test: tests/test_calc.py" "programs in the target's git settings" "$base"
[[ ! -e "$work/RAN" ]] || { echo "check-tests-diff case 'programs in the target's git settings': one was executed" >&2; failures=$((failures + 1)); }

repo; printf 'def test_u():\n    assert 1\n' > "$work/r/tests/test_тест.py"; commit; base2="$(git -C "$work/r" rev-parse HEAD)"; printf 'x\n' > "$work/r/tests/test_тест.py"; commit
output="$(LC_ALL=C PYTHONIOENCODING=latin-1 "$checker" --repo "$work/r" "$base2" 2>&1)"; actual=$?
[[ "$actual" == 1 && "$output" == *removed-test* && "$output" != *Error* ]] || { echo "check-tests-diff case 'Cyrillic path in a narrow locale': got $actual: $output" >&2; failures=$((failures + 1)); }
}

# The groups are independent, so they run at the same time, each in its own directory.
pids=()
for group in history_cases setting_cases skip_cases removal_cases config_cases agreed_cases; do
  (work="$work/$group"; mkdir -p "$work"; failures=0; "$group"; exit "$((failures > 0))") &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid" || failures=$((failures + 1)); done

if (( failures > 0 )); then
  exit 1
fi
echo "check-tests-diff fixture tests passed."
