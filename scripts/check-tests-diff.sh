#!/usr/bin/env bash
# Report suspicious test changes in a target repository. Never writes.
#
# Usage: scripts/check-tests-diff.sh [--repo <dir>] [--tests-commit <sha>] <base> [<head>]
#   --repo          repository to inspect (default: current directory)
#   --tests-commit  the tests-only commit recorded in the task card; agreed tests are compared from it to <head>
#   <base>          branch or commit the change started from; the script diffs from merge-base(<base>, <head>)
# Exit codes: 0 no findings, 1 findings, 2 usage or internal error.
#
# Heuristic for reviewers. It cannot see an assertion weakened in place (for example `== 3` changed to
# `is not None`), a test wrapped in a block comment or a condition that is never true, or a CI job that stopped
# running the tests, so a clean result is not proof: read the test diff. A finding may be an honest refactor; the
# reviewer explains every one.
set -uo pipefail

usage() { echo "usage: $0 [--repo <dir>] [--tests-commit <sha>] <base> [<head>]" >&2; exit 2; }

repo="."
tests_commit=""
positional=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) [[ $# -ge 2 && -n "$2" ]] || usage; repo="$2"; shift 2 ;;
    --tests-commit) [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage; tests_commit="$2"; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    -*) usage ;;
    *) positional+=("$1"); shift ;;
  esac
done
[[ ${#positional[@]} -ge 1 && ${#positional[@]} -le 2 ]] || usage

python3 -X utf8 -I - "$(dirname "$0")" "$repo" "$tests_commit" "${positional[0]}" "${positional[1]:-HEAD}" <<'PY'
import json
import re
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
from agent_tests import DEFINITION, changed_lines, is_test_path, without_comments

repo, tests_commit, base_ref, head = sys.argv[2:6]
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")


def fail(message):
    print(f"usage error: {message}", file=sys.stderr)
    sys.exit(2)


def git(*args, check=True):
    if args[0] == "diff":
        # The target's own diff settings and .gitattributes must not hide a change or run a program.
        args = ("diff", "--no-ext-diff", "--no-textconv", "--no-color", "--text", "--ignore-submodules=none", *args[1:])
    result = subprocess.run(["git", "--literal-pathspecs", "-c", "core.quotePath=false", "-c", "core.fsmonitor=false",
                             "-c", "diff.noprefix=false", "-C", repo, *args],
                            capture_output=True, text=True, encoding="utf-8", errors="replace")
    if check and result.returncode != 0:
        fail(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return result


TEST_CONFIG = re.compile(
    r"(^|/)(conftest\.py|pytest\.ini|tox\.ini|phpunit(\.dist)?\.xml(\.dist)?|\.mocharc\.[^/]+|karma\.conf\.[^/]+|\.rspec"
    r"|(jest|vitest|playwright|cypress)\.config\.[^/]+)$"
)
# Shared configuration files: only these settings decide which tests run.
PYTHON_CONFIG = re.compile(r"(^|/)(pyproject\.toml|setup\.cfg)$")
PYTHON_SETTING = re.compile(r"\b(addopts|testpaths|norecursedirs|python_files|python_classes|python_functions|collect_ignore)\b|--(ignore|deselect)\b")
SKIP = re.compile(
    r"(?<![\w])skip\s*(\(|['\"])|\.skip\b|mark\.skip|@skip|unittest\.skip|\bskipTest\b|\bSkipTest\b|\bXCTSkip|\bxfail\b"
    r"|\bmarkTest(Skipped|Incomplete)\b|\.(only|todo|fixme|failing)\s*\(|\b(skip|todo|only)\s*:\s*(?!false\b)\S|\bSkip\s*=\s*\""
    r"|(?<![.\w])x(it|describe|specify|context|test)\s*(\(|['\"])|(?<![.\w])f(it|describe|context)\s*(\(|['\"])"
    r"|@Disabled\b|@Ignored?\b|\[Ignore\b|\bt\.Skip|#\[ignore\b|(?<![.\w])pending\s*(\(|['\"])"
)
ASSERTION = re.compile(r"\bassert|\bexpect\s*\(|\.should\b|\brequire\.|\bAssert\.|\bXCTAssert|\bt\.(Error|Fatal)|\b(EXPECT|ASSERT)_[A-Z]+")
IN_SOURCE = re.compile(r"#\[(cfg\(test\)|(\w+::)?test\])")  # Rust keeps unit tests in the source file


def is_test(path):
    return is_test_path(path) or bool(TEST_CONFIG.search(path))


def show(ref, path):
    blob = git("cat-file", "blob", f"{ref}:{path}", check=False)
    return blob.stdout if blob.returncode == 0 else ""


def name_status(*args):
    """Yield (kind, old path, new path) for a diff; paths may hold any character."""
    fields = iter(git("diff", "--name-status", "-z", *args).stdout.split("\0"))
    for kind in fields:
        if kind:
            old = next(fields)
            yield kind[0], old, next(fields) if kind[0] in "RC" else old


def count(pattern, lines):
    return sum(len(pattern.findall(line)) for line in lines)


def line_findings(old, new, path, old_path=None):
    diff = git("diff", "-U0", "--no-renames", old, new, "--", *( [old_path] if old_path and old_path != path else [] ), path).stdout
    removed, added = (without_comments(lines) for lines in changed_lines(diff))
    found = []
    if TEST_CONFIG.search(path) and (removed or added):
        found.append(f"test-config-changed: {path}")
    if count(DEFINITION, removed) > count(DEFINITION, added):
        found.append(f"removed-test: {path}: {count(DEFINITION, removed) - count(DEFINITION, added)} test definition(s) removed")
    if count(SKIP, added) > count(SKIP, removed):
        found.append(f"skip-marker: {path}: {count(SKIP, added) - count(SKIP, removed)} skip or focus marker(s) added")
    if count(ASSERTION, removed) > count(ASSERTION, added):
        found.append(f"fewer-assertions: {path}: {count(ASSERTION, removed) - count(ASSERTION, added)} assertion(s) fewer")
    return found


def runner_findings(old, new, path):
    """Changes to the settings in shared configuration files that decide which tests run."""
    changed = False
    if PYTHON_CONFIG.search(path):
        changed = any(PYTHON_SETTING.search(line) for lines in changed_lines(git("diff", "-U0", old, new, "--", path).stdout) for line in lines)
    elif path.rsplit("/", 1)[-1] == "package.json":
        settings = []
        for ref in (old, new):
            try:
                data = json.loads(show(ref, path))
                scripts = data.get("scripts") or {}
                settings.append({**{k: v for k, v in scripts.items() if "test" in k}, **{k: data[k] for k in ("jest", "mocha", "ava", "vitest") if k in data}})
            except (ValueError, AttributeError):
                settings.append({})
        changed = any(settings[1].get(key) != value for key, value in settings[0].items())
    return [f"test-config-changed: {path}"] if changed else []


try:
    # Changed paths are printed relative to the repository root, so run every command from there.
    repo = git("rev-parse", "--show-toplevel").stdout.rstrip("\n")
    for ref in [base_ref, head] + ([tests_commit] if tests_commit else []):
        if git("rev-parse", "--verify", "--quiet", ref + "^{commit}", check=False).returncode != 0:
            fail(f"unknown commit {ref!r}")
    if tests_commit and git("merge-base", "--is-ancestor", tests_commit, head, check=False).returncode != 0:
        fail(f"--tests-commit {tests_commit} is not an ancestor of {head}")
    base = git("merge-base", base_ref, head).stdout.strip()

    findings = []
    for kind, old, path in name_status("--find-renames", base, head):
        if kind == "D" and is_test(old):
            findings.append(f"deleted-test-file: {old}")
        elif kind == "R" and is_test(old) and not is_test(path):
            findings.append(f"moved-out-of-tests: {old} -> {path}")
        elif kind == "T" and is_test(path):
            findings.append(f"test-replaced: {path}: the file became a symlink, or the reverse")
        elif is_test(path) or IN_SOURCE.search(show(base, old)):
            findings.extend(line_findings(base, head, path, old))
        else:
            findings.extend(runner_findings(base, head, path))

    if tests_commit:
        # Agreed tests: every test file, and every file into which the tests commit itself put a test.
        agreed = {path for path in git("ls-tree", "-r", "-z", "--name-only", tests_commit).stdout.split("\0") if is_test(path)}
        touched, start = set(), git("merge-base", base_ref, tests_commit).stdout.strip()
        for _, _, path in name_status("--no-renames", start, tests_commit):
            touched.add(path)
        holding = {path for path in touched - agreed if DEFINITION.search(show(tests_commit, path)) and not path.endswith(".md")}
        for kind, _, path in name_status("--no-renames", tests_commit, head):
            if path not in agreed | holding:
                continue
            if path not in touched and show(head, path) == show(base_ref, path):
                continue  # arrived with a merge of the base branch
            if kind == "D":
                findings.append(f"agreed-test-removed-or-renamed: {path}")
                continue
            if path in agreed:
                findings.append(f"changed-after-tests-commit: {path}")
            findings.extend(f"after tests commit, {item}" for item in line_findings(tests_commit, head, path))

    findings = list(dict.fromkeys(findings))
except SystemExit:
    raise
except Exception as error:  # report internal errors as exit 2, never as "findings"
    print(f"internal error: {error}", file=sys.stderr)
    sys.exit(2)

if findings:
    print("\n".join(findings))
    print(f"{len(findings)} suspicious test change(s). The reviewer must explain each one.", file=sys.stderr)
    sys.exit(1)
print("No suspicious test changes found (heuristic, not proof: still read the test diff).")
PY
