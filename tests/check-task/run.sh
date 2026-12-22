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
card Fast 'n/a' 'n/a'; expect 0 "Fast route skips approval and tests"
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

if [[ "$failures" -gt 0 ]]; then
  echo "check-task fixture tests: $failures failure(s)" >&2
  exit 1
fi
echo "check-task fixture tests passed."
