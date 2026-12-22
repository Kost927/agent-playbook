#!/usr/bin/env bash
# Fixture tests for scripts/check-task.sh: builds a throwaway repository and asserts exit codes.
set -uo pipefail

playbook_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
checker="$playbook_root/scripts/check-task.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
repo="$work/repo"
notes="$work/notes"

git init -q "$repo"
git -C "$repo" config user.email t@example.invalid
git -C "$repo" config user.name t
mkdir -p "$notes"
printf '# x\n' > "$repo/README.md"; git -C "$repo" add README.md; git -C "$repo" commit -q -m base
cat > "$notes/acceptance.md" <<'MD'
# Acceptance

## Plan

| AC | Step |
| --- | --- |
| AC1 | open the page |

## Results

pending
MD
plan_hash="$(tr -d '\r' < "$notes/acceptance.md" | sed -n '/^## Plan *$/,/^## Results *$/p' | git -C "$repo" hash-object --stdin)"
printf 'test\n' > "$repo/test_x.py"; git -C "$repo" add test_x.py
git -C "$repo" commit -q -m "add failing tests" -m "Task: 1"$'\n'"AC: AC1"$'\n'"Acceptance plan hash: $plan_hash"
tests_sha="$(git -C "$repo" rev-parse --short HEAD)"
printf '# UX\n' > "$notes/ux-flow.md"
printf 'code\n' > "$repo/x.py"; git -C "$repo" add x.py; git -C "$repo" commit -q -m "implement"
git -C "$repo" commit -q --allow-empty -m "other task plan" -m "Task: 2"$'\n'"Acceptance plan hash: 1111111111111111111111111111111111111111"
head_sha="$(git -C "$repo" rev-parse --short HEAD)"

card() {
  printf '# Task: `1 — x`\n\nRoute: `%s`  \nStatus: `review`  \nApproved: `%s`  \nTests commit: `%s`  \nAcceptance plan commit: `%s`  \nHuman-facing change: `%s`  \n' "$1" "$2" "$3" "${5:-n/a}" "${4:-no — library code}" > "$notes/task.md"
}
printf 'Reviewed commit: `%s`\n' "$head_sha" > "$notes/review.md"
printf 'Summary in words.\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"

expect() {
  local expected="$1" name="$2"
  shift 2
  local output code
  output="$("$checker" --repo "$repo" --card "$notes/task.md" "$@" 2>&1)"; code=$?
  if [[ "$code" != "$expected" ]]; then
    echo "check-task case '$name': expected exit $expected, got $code" >&2
    echo "$output" >&2
    failures=$((failures + 1))
  fi
}

all=(--review "$notes/review.md" --pr "$notes/pr.md" --acceptance "$notes/acceptance.md")
card Standard '2026-12-22 "approve"' "$tests_sha"; expect 0 "complete Standard task" "${all[@]}"
card Standard '2026-12-22' "$tests_sha"; expect 1 "approval without a quoted reply" "${all[@]}"
card Standard '2026-12-22 "approve"' "deadbeef"; expect 1 "unknown tests commit" "${all[@]}"
card Fast 'n/a' 'n/a'; expect 0 "Fast route skips approval, tests, and review"
card Standard '2026-12-22 "approve"' "$tests_sha"
printf 'Reviewed commit: `%s`\n' "$tests_sha" > "$notes/review.md"; expect 1 "HEAD is not the reviewed commit" "${all[@]}"
printf 'Reviewed commit: `%s`\n' "$head_sha" > "$notes/review.md"
printf 'Summary `<one line>`\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"; expect 1 "placeholder left in pull request text" "${all[@]}"
printf 'Summary in words.\n' > "$notes/pr.md"; expect 1 "pull request text without Task and AC" "${all[@]}"
printf 'Summary in words.\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"
sed -i.bak 's/open the page/open the other page/' "$notes/acceptance.md"; expect 1 "acceptance Plan changed after its hash" "${all[@]}"
sed -i.bak 's/open the other page/open the page/' "$notes/acceptance.md"
card standard '2026-12-22 «так»' "$tests_sha"; expect 0 "lowercase route and guillemet quote" "${all[@]}"
card 'Fast → Standard' '2026-12-22 “ok”' "$tests_sha"; expect 0 "escalated route uses the heavier one" "${all[@]}"
card 'Fast → Standard' 'n/a' 'n/a'; expect 1 "escalated route still needs approval" "${all[@]}"
card Unknown 'n/a' 'n/a'; expect 1 "unknown route fails"
card Standard '2026-12-22 "approve"' "$tests_sha"
printf 'Adds a `<button>` to the form.\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"; expect 0 "HTML tag in pull request text is fine" "${all[@]}"
printf 'Summary.\n\nTask: <first task id>\nAC: AC1\n' > "$notes/pr.md"; expect 1 "bare template placeholder" "${all[@]}"
printf 'Summary in words.\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"
printf 'Reviewed commit: `%s`\n\nDelta review\nReviewed commit: `%s`\n' "$tests_sha" "$head_sha" > "$notes/review.md"; expect 0 "latest delta review counts" "${all[@]}"
printf '# Acceptance\n\n## Plan\n\nstep\n\n## Results' > "$notes/plain.md"
nl_hash="$(tr -d '\r' < "$notes/plain.md" | sed -n '/^## Plan *$/,/^## Results *$/p' | git -C "$repo" hash-object --stdin)"
git -C "$repo" commit -q --allow-empty -m "plan fix" -m "Task: 1"$'\n'"Acceptance plan hash: $nl_hash"
head_sha="$(git -C "$repo" rev-parse --short HEAD)"; printf 'Reviewed commit: `%s`\n' "$head_sha" > "$notes/review.md"
expect 0 "hash matches sed when Results has no trailing newline" --review "$notes/review.md" --pr "$notes/pr.md" --acceptance "$notes/plain.md"
basics=(--review "$notes/review.md" --pr "$notes/pr.md")
ok='2026-12-22 "approve"'
card Standard 'no — asked "approve?", no reply yet' "$tests_sha"; expect 1 "quoted question is not an approval" "${basics[@]}"
card Standard "$ok" "$head_sha"; expect 1 "tests commit equal to HEAD" "${basics[@]}"
base_sha="$(git -C "$repo" rev-list --max-parents=0 HEAD)"
card Standard "$ok" "$base_sha"; expect 1 "listed commit has no tests" "${basics[@]}"
card Standard "$ok" "$tests_sha" yes; expect 1 "human-facing answer without a UX flow" "${basics[@]}"
card Standard "$ok" "$tests_sha" 'yes — ux-flow.md'; expect 1 "human-facing change without an acceptance plan" "${basics[@]}"
card Standard "$ok" "$tests_sha" 'yes — ux-flow.md' "$tests_sha"; expect 0 "human-facing change with an acceptance plan" "${basics[@]}"
card Standard "$ok" 'n/a — no test runner' 'no — batch job' "$tests_sha"; expect 0 "no test runner uses the plan commit" "${basics[@]}"
card Standard "$ok" "$tests_sha"; sed -i.bak '/Human-facing/d' "$notes/task.md"; expect 1 "human-facing line missing" "${basics[@]}"
card Standard "$ok" "$tests_sha"
printf 'Returns `Map<String, Integer>` when a < b and c > d; see <a href="x">docs</a>.\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"; expect 0 "generics, comparisons and links are not placeholders" "${basics[@]}"
printf 'Summary in words.\n\nTask: 1\nAC: AC1\n' > "$notes/pr.md"
printf '**Reviewed commit:** `%s`\n' "$head_sha" > "$notes/review.md"; expect 0 "bold review label" "${basics[@]}"
mkdir -p "$repo/docs/agent/tasks/1"; records="$repo/docs/agent/tasks/1"
cp "$notes/task.md" "$records/task.md"; cp "$notes/review.md" "$records/review-report.md"; git -C "$repo" add docs; git -C "$repo" commit -q -m "record review"
in_repo() { local want="$1" name="$2" code; "$checker" --repo "$repo" --card "$records/task.md" --review "$records/review-report.md" --pr "$notes/pr.md" >/dev/null 2>&1; code=$?
  [[ "$code" == "$want" ]] || { echo "check-task case '$name': expected exit $want, got $code" >&2; failures=$((failures + 1)); }; }
in_repo 0 "committing only the card and review report keeps the review valid"
printf 'AC9\n' > "$records/specification.md"; git -C "$repo" add docs; git -C "$repo" commit -q -m "change spec"; in_repo 1 "a specification change after review needs a new review"
git -C "$repo" reset -q --hard HEAD~1; printf 'more\n' >> "$repo/x.py"; git -C "$repo" commit -qam "late code"; in_repo 1 "code after review needs a new review"
expect 2 "missing card argument is a usage error" --card

# ---- One small repository per case. Card fields come from variables, so each case names only what it changes.
new_repo() {
  git init -q --template= "$r"; git -C "$r" config user.email t@example.invalid; git -C "$r" config user.name t
  mkdir -p "$r/tests" "$r/docs/agent/tasks/7"; printf 'x\n' > "$r/README.md"; save base "Start"; git -C "$r" branch -q trunk
}
# Starting points are built once per group and copied, which is much faster than new commits for every case.
start_from() { rm -rf "$r"; cp -R "$work/start-$1" "$r"; }
fresh() {
  folder="$r/docs/agent/tasks/7"; cardfile="$folder/task.md"; reviewfile="$folder/review-report.md"
  route=Standard approved='2026-12-22 "approve"' human='no — library code' tests='' plan='n/a' extra=''
  if [[ -d "$work/start-fresh" ]]; then start_from fresh; else rm -rf "$r"; new_repo; cp -R "$r" "$work/start-fresh"; fi
  base="$(git -C "$r" rev-parse HEAD)"
}
save() { git -C "$r" add -A; git -C "$r" -c core.fsmonitor=false commit -q --allow-empty -m "${1:-change}" -m "${2:-Task: 7}"; sha="$(git -C "$r" rev-parse HEAD)"; }
other_branch() { sha="$(git -C "$r" commit-tree -p "$base" -m "Acceptance plan hash: x" "$base^{tree}")"; } # a commit HEAD does not contain
add_tests() { printf 'def test_a():\n    assert f()\n' > "$r/tests/test_a.py"; save tests; tests="$sha"; }
implement() { printf 'def f(): pass\n' > "$r/x.py"; save implement; }
write_card() { printf '# Task: `7 — x`\n\nRoute: %s  \nApproved: %s  \nHuman-facing change: %s  \nTests commit: %s  \nAcceptance plan commit: %s  \n%s\n' "$route" "$approved" "$human" "$tests" "$plan" "$extra" > "$cardfile"; }
write_review() { printf 'Reviewed commit: `%s` · Scope: `final`\n' "${1:-$(git -C "$r" rev-parse HEAD)}" > "$reviewfile"; }
ready() {
  fresh
  if [[ -d "$work/start-ready" ]]; then start_from ready; tests="$(git -C "$r" rev-parse HEAD~1)"
  else add_tests; implement; cp -R "$r" "$work/start-ready"; fi
  write_card; write_review
}
# is <exit code> <text in the output> <name> [arguments]
is() {
  local want="$1" text="$2" name="$3" out code; shift 3
  [[ $# -gt 0 ]] || set -- --review "$reviewfile"
  out="$("$checker" --repo "$r" --card "$cardfile" "$@" 2>&1)"; code=$?
  if [[ "$code" != "$want" || "$out" != *"$text"* || "$out" == *Traceback* ]]; then
    echo "check-task case '$name': expected exit $want with '$text', got $code" >&2; echo "$out" >&2; failures=$((failures + 1))
  fi
}
no_runner() { fresh; printf '# A\n\n## Plan\n\n1. open\n\n## Results\n\npending\n' > "$folder/acceptance.md"; save plan; plan="$sha"; tests='n/a — No test runner'; implement; write_card; write_review; }
ux() { fresh; human='yes — `docs/agent/tasks/7/ux-flow.md`'; printf '# UX\n' > "$folder/ux-flow.md"; add_tests; printf '# A\n\n## Plan\n\n1. open\n\n## Results\n\npending\n' > "$folder/acceptance.md"; save plan; plan="$sha"; implement; write_card; write_review; }
pr_case() { ready; printf '%b\n\nTask: 7\n%s\n' "$2" "${4:-AC: AC1}" > "$folder/pr.md"; is "$1" "pull request text" "$3" --review "$reviewfile" --pr "$folder/pr.md"; }
accept() { is "$1" "$2" "$3" --review "$reviewfile" --acceptance "$folder/acceptance.md"; }
basic_cases() {
ready; is 0 "5/5 passed" "complete task"
}

# Tests before implementation.
tests_first() {
fresh; printf 'def test_a():\n    assert f()\n' > "$r/tests/test_a.py"; printf 'def f(): pass\n' > "$r/x.py"; save both; tests="$sha"; write_card; save card; write_review
is 1 "FAIL: tests commits" "tests and implementation in one commit"
fresh; implement; add_tests; write_card; save card; write_review; is 1 "FAIL: tests commits" "implementation before the tests"
is 1 "FAIL: tests commits" "implementation before the tests, base named" --base trunk --review "$reviewfile"
fresh; add_tests; write_card; write_review; is 1 "HEAD itself" "nothing committed after the tests"
fresh; add_tests; tests="$base"; implement; write_card; write_review; is 1 "FAIL: tests commits" "a listed commit without tests"
fresh; add_tests; git -C "$r" branch -qf trunk HEAD; implement; write_card; write_review; is 1 "already in" "a tests commit from before the task" --base trunk --review "$reviewfile"
fresh; add_tests; git -C "$r" branch -qf trunk HEAD; implement; extra='Base: `trunk`'; write_card; write_review; is 1 "already in" "the base recorded in the card"
fresh; add_tests; printf 'def test_b():\n    assert 1\n' > "$r/tests/test_b.py"; save more; write_card; save card; write_review; is 0 "tests commits" "a task that only adds tests"
fresh; add_tests; git -C "$r" rm -q tests/test_a.py; save gone; tests="$sha"; implement; write_card; write_review; is 1 "FAIL: tests commits" "a commit that only deletes tests"
fresh; printf 'You can run it (again) here\n' > "$r/README.md"; save docs; tests="$sha"; implement; write_card; write_review; is 1 "no listed commit" "prose is not a test"
fresh; printf 'fn f() {}\n#[cfg(test)]\nmod t {\n    #[test]\n    fn a() {}\n}\n' > "$r/lib.rs"; save tests; tests="$sha"; printf 'fn f() { g() }\n#[cfg(test)]\nmod t {\n    #[test]\n    fn a() {}\n}\n' > "$r/lib.rs"; save implement; write_card; write_review
is 0 "PASS: tests commits" "tests kept inside a source file"
fresh; git -C "$r" checkout -q -b side; add_tests; git -C "$r" checkout -q -; git -C "$r" merge -q --no-ff -m merge side; tests="$(git -C "$r" rev-parse HEAD)"; implement; write_card; write_review; is 0 "PASS: tests commits" "tests merged in by a merge commit"
fresh; add_tests; implement; tests='1234567'; write_card; write_review; is 1 "not in this clone" "a sha that does not exist"
fresh; add_tests; implement; other_branch; tests="$sha"; write_card; write_review; is 1 "not ancestors of HEAD" "a commit on another branch"
fresh; add_tests; implement; tests='' plan="$base"; write_card; write_review; is 1 "needs the commit sha" "an empty field does not read the next line"
}

# Repositories without a test runner use the plan commit.
no_runner_cases() {
no_runner; is 0 "acceptance plan commits" "no test runner"
no_runner; plan="$base"; write_card; is 1 "no listed commit changes an acceptance plan" "plan commit without a plan"
}

# Human-facing changes.
human_cases() {
ux; is 0 "PASS: human-facing" "UX flow and plan"
ux; rm "$folder/ux-flow.md"; is 1 "ux-flow.md" "the named UX flow does not exist"
ux; plan="$base"; write_card; is 1 "FAIL: human-facing" "plan commit without a plan, with a test runner"
ux; plan="$(git -C "$r" rev-parse HEAD)"; write_card; is 1 "FAIL: human-facing" "plan commit equal to HEAD"
ux; other_branch; plan="$sha"; write_card; is 1 "FAIL: human-facing" "plan commit on another branch"
ux; human='yes — ux-flow.md'; write_card; is 0 "PASS: human-facing" "UX flow named relative to the card"
ux; human='yes — https://design.example/flow'; write_card; is 0 "PASS: human-facing" "UX flow kept in a design tool"
}

# Review and record keeping.
review_cases() {
ready; is 1 "FAIL: reviewed commit" "Standard without a review" --pr /dev/null
ready; printf 'No sha here\n' > "$reviewfile"; is 1 "FAIL: reviewed commit" "review without a commit"
for name in review.md final-review.md reviews/phase-1.md handoff-2.md evidence/a.png pull-request.md pr-body.md squash-message.md; do
  ready; mkdir -p "$(dirname "$folder/$name")"; printf 'x\n' > "$folder/$name"; save records; is 0 "only this task's records" "record $name after review"
done
ready; printf 'x\n' > "$folder/notes.md"; save records; is 1 "docs/agent/tasks/7/notes.md" "the failure names the file that broke the review"
ready; printf 'late\n' > "$r/x.py"; save late; is 1 "x.py" "the failure names late code"
}
more_review_cases() {
ready; rm -r "$folder"; cardfile="$r/docs/agent/tasks/001-scaffold.md" reviewfile="$r/docs/agent/tasks/001-scaffold-review.md"; write_card; write_review; save records; is 0 "only this task's records" "flat card and review names"
printf 'x\n' > "$r/docs/agent/tasks/002-other.md"; save other; is 1 "002-other.md" "another flat card is not this task's record"
ready; cardfile="$r/task.md"; write_card; save records; is 1 "FAIL: reviewed commit" "a card in the repository root allows nothing else"
ready; sha="$(git -C "$r" commit-tree -p "$base" -m same "HEAD^{tree}")"; write_review "$sha"; is 1 "not an ancestor" "a review of another commit with the same files"
ready; other_branch; write_review "$sha"; is 1 "FAIL: reviewed commit" "a review of another branch"
ux; sed -i.bak 's/pending/AC1 pass/' "$folder/acceptance.md"; rm "$folder/acceptance.md.bak"; save results; is 0 "only this task's records" "acceptance Results after review"
ux; sed -i.bak 's/1. open/1. skip/' "$folder/acceptance.md"; rm "$folder/acceptance.md.bak"; save results; is 1 "FAIL: reviewed commit" "acceptance Plan after review"
ready; git init -q "$work/lib$$" 2>/dev/null; git -C "$work/lib$$" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m one; one="$(git -C "$work/lib$$" rev-parse HEAD)"
git -C "$r" config -f .gitmodules submodule.lib.path lib; git -C "$r" config -f .gitmodules submodule.lib.url ./lib; git -C "$r" config -f .gitmodules submodule.lib.ignore all
git -C "$r" config submodule.lib.ignore all; git -C "$r" add .gitmodules; git -C "$r" update-index --add --cacheinfo "160000,$one,lib"; git -C "$r" commit -q -m sub; write_review
git -C "$r" update-index --cacheinfo "160000,$base,lib"; git -C "$r" commit -q -m bump; is 1 "FAIL: reviewed commit" "a submodule moved after review"
ready; printf 'late\n' > "$r/x.py"; save late; extra="Accepted without review: \`$sha\` 2026-12-22 \"push it, I read the diff\""; write_card; is 0 "owner accepted" "owner accepted an unreviewed commit"
save card; is 0 "owner accepted" "records after the owner's acceptance"
printf 'later\n' > "$r/x.py"; save later; is 1 "FAIL: reviewed commit" "code after the owner's acceptance"
ready; printf 'late\n' > "$r/x.py"; save late; extra="Accepted without review: \`$sha\` 2026-12-22"; write_card; is 1 "FAIL: reviewed commit" "acceptance without a quoted reply"
}

# Ways people write the fields.
field_cases() {
ready; write_card; sed -i.bak -E 's/^(Route|Tests commit|Approved|Human-facing change):/**\1:**/' "$cardfile"; is 0 "5/5" "bold field names"
ready; sed -i.bak -E 's/^(Route|Tests commit|Approved|Human-facing change):/**\1**:/' "$cardfile"; is 0 "5/5" "bold names with the colon outside"
ready; tr -d '\r' < "$cardfile" | sed 's/$/\r/' > "$cardfile.crlf"; mv "$cardfile.crlf" "$cardfile"; is 0 "5/5" "CRLF card"
ready; tests="[$(printf %.8s "$tests")](https://git.example/commit/$tests)"; write_card; is 0 "5/5" "linked sha"
ready; tests="$(tr a-f A-F <<<"$tests")"; write_card; is 0 "5/5" "uppercase sha"
ready; printf '| Reviewed commit | `%s` |\n' "$(git -C "$r" rev-parse HEAD)" > "$reviewfile"; is 0 "HEAD was reviewed" "reviewed commit in a table"
for reply in '2026-12-22 14:05 "ok"' '2026-12-22 „ok"' '2026-12-22 „так“' '2026-12-22 "ok, but use <b>"' "2026-12-22 'ok'"; do ready; approved="$reply"; write_card; is 0 "5/5" "approval $reply"; done
for reply in '`<YYYY-MM-DD "<the human'"'"'s approving reply, quoted>">`' '2026-12-22 "<reply>"' '2026-12-22' '"ok"' ''; do ready; approved="$reply"; write_card; is 1 "FAIL: approval" "no approval in: $reply"; done
fresh; route='Fast — full tests not needed'; write_card; is 0 "PASS: route — Fast" "a comment after the route" --card "$cardfile"
fresh; route='Fast, escalated to Standard'; write_card; is 1 "PASS: route — Standard" "an escalation named after the route" --card "$cardfile"
fresh; route='<Direct | Fast | Standard | Full>'; write_card; is 1 "FAIL: route" "unfilled route" --card "$cardfile"
}

# Pull request text.
pr_cases() {
pr_case 0 'Adds the `<title>` tag, an SVG `<path>`, and `List<file>`.' "HTML and SVG names"
pr_case 0 'Uses `<Button />`, `<br />`, `<button disabled>`, and `<input type="text" required>`.' "tags with attributes"
pr_case 1 'Set `<BASE_URL>` first.' "upper-case placeholder"
pr_case 1 'See `<path to the file>`.' "described placeholder"
pr_case 1 '- `<sha>` — `<subject>` (Task: `<id>`, AC: `<ids>`)' "unchanged template line"
pr_case 1 'Done.' "no AC line" "Refs: 1"
}

# Acceptance plan.
acceptance_cases() {
ux; accept 0 "PASS: acceptance plan" "committed Plan equals the plan commit"
ux; sed -i.bak 's/1. open/1. skip/' "$folder/acceptance.md"; rm "$folder/acceptance.md.bak"; save edit; write_review; accept 1 "FAIL: acceptance plan" "committed Plan edited after its commit"
ux; sed -i.bak '/## Results/d' "$folder/acceptance.md"; rm "$folder/acceptance.md.bak"; accept 1 "FAIL: acceptance plan" "missing Results heading"
hashed() { fresh; printf 'docs/agent/tasks/\n' > "$r/.gitignore"; save ignore; printf '## Plan\r\n\n1. open\n\n## Results\n' > "$folder/acceptance.md"
  hash="$(tr -d '\r' < "$folder/acceptance.md" | sed -n '/^## Plan *$/,/^## Results *$/p' | git hash-object --stdin)"
  printf 'def test_a():\n    assert f()\n' > "$r/tests/test_a.py"; save tests "Task: 7"$'\n'"Acceptance plan hash: \`$hash\`"; tests="$sha"; implement; write_card; write_review; }
hashed; accept 0 "PASS: acceptance plan" "hash in backticks, CRLF plan"
hashed; printf '## Plan\n\n1. skip\n\n## Results\n' > "$folder/acceptance.md"; git -C "$r" add -f "$folder/acceptance.md"; accept 1 "FAIL: acceptance plan" "staging the file does not hide a changed Plan"
hashed; printf 'nothing\n' > "$folder/acceptance.md"; accept 1 "headings" "acceptance file without headings"
}

# Nothing named in the target's git settings runs.
settings_cases() {
ready; printf '#!/bin/sh\ntouch "%s/RAN"\nexit 1\n' "$work" > "$work/evil.sh"; chmod +x "$work/evil.sh"; printf '## Plan\n\n## Results\n' > "$folder/acceptance.md"
for key in core.fsmonitor gpg.program diff.external diff.x.textconv; do git -C "$r" config "$key" "$work/evil.sh"; done
git -C "$r" config log.showSignature true; mkdir -p "$r/.git/info"; printf '* diff=x\n' > "$r/.git/info/attributes"
signed="$(git -C "$r" cat-file commit HEAD | awk '/^committer/ {print; print "gpgsig -----BEGIN PGP SIGNATURE-----"; print " x"; print " -----END PGP SIGNATURE-----"; next} {print}' | git -C "$r" hash-object -t commit -w --stdin)"
git -C "$r" update-ref HEAD "$signed"; write_review; rm -f "$work/RAN"
"$checker" --repo "$r" --card "$cardfile" --review "$reviewfile" --acceptance "$folder/acceptance.md" >/dev/null 2>&1
[[ ! -e "$work/RAN" ]] || { echo "check-task case 'programs in the target's git settings': one was executed" >&2; failures=$((failures + 1)); }
if git init -q --object-format=sha256 "$work/probe256" 2>/dev/null; then
  init_format=sha256; fresh256() { fresh; rm -rf "$r/.git"; git init -q --object-format=sha256 "$r"; git -C "$r" config user.email t@example.invalid; git -C "$r" config user.name t; save base; base="$sha"; }
  fresh256; add_tests; implement; write_card; write_review; is 0 "5/5" "SHA-256 repository"
fi
}
# The gate before the first implementation edit: the tests and plan commits may still be HEAD, and no review exists yet.
before_code_cases() {
local plan_text='# A\n\n## Plan\n\n1. open\n\n## Results\n\npending\n'
fresh; add_tests; write_card; is 0 "SKIP: reviewed commit" "ready to implement" --before-code
write_review; is 1 "HEAD itself" "without the flag the same state fails" --review "$reviewfile"
fresh; human='yes — ux-flow.md'; printf '# UX\n' > "$folder/ux-flow.md"; add_tests; write_card; is 1 "FAIL: human-facing" "human-facing change without a plan" --before-code
printf "$plan_text" > "$folder/acceptance.md"; save plan; plan="$sha"; write_card; is 0 "PASS: human-facing" "the plan commit is HEAD" --before-code
fresh; tests='n/a — no test runner'; printf "$plan_text" > "$folder/acceptance.md"; save plan; plan="$sha"; write_card; is 0 "PASS: acceptance plan commits" "no test runner" --before-code
fresh; write_card; is 1 "FAIL: tests commits" "no tests commit" --before-code
fresh; add_tests; approved='n/a'; write_card; is 1 "FAIL: approval" "no approval" --before-code
fresh; printf 'def test_a():\n    assert f()\n' > "$r/tests/test_a.py"; printf 'def f(): raise NotImplementedError\n' > "$r/x.py"; save tests; tests="$sha"; write_card; is 0 "PASS: tests commits" "tests with a stub" --before-code
fresh; tests="$base"; write_card; is 1 "no listed commit" "a listed commit without tests" --before-code
fresh; add_tests; implement; write_card; is 1 "x.py changed after" "implementation is already committed" --before-code
}
pids=()
# The groups are independent, so they run at the same time, each in its own directory.
groups=(basic_cases tests_first no_runner_cases human_cases review_cases more_review_cases field_cases pr_cases acceptance_cases settings_cases before_code_cases)
for group in "${groups[@]}"; do
  (work="$work/$group"; mkdir -p "$work"; r="$work/case"; failures=0; "$group"; exit "$((failures > 0))") &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid" || failures=$((failures + 1)); done

if [[ "$failures" -gt 0 ]]; then
  echo "check-task fixture tests: $failures failure(s)" >&2
  exit 1
fi
echo "check-task fixture tests passed."
