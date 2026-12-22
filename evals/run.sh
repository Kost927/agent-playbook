#!/usr/bin/env bash
# Behavior evals: run the agent on scenario repositories and grade each run with a judge.
#
# Usage: evals/run.sh [scenario ...]        (default: every directory under evals/scenarios)
# Environment:
#   EVAL_MODEL         model for the agent and the judge (default: the CLI default)
#   EVAL_BUDGET_USD    spending cap per agent run (default: 5)
#   EVAL_KEEP=1        keep the scenario working copies under evals/results/<run>/
#
# Each scenario directory holds prompt.txt, rubric.md, and optionally fixture/ (files copied over the
# examples/task-tracker base) and setup.sh (run inside the working copy after the baseline commit).
# Runs cost tokens and are not deterministic, so they are not part of scripts/validate.sh.
# Exit codes: 0 every scenario passed, 1 a scenario failed or errored, 2 usage error.
set -uo pipefail

playbook="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scenarios_dir="$playbook/evals/scenarios"
run_id="$(date +%Y%m%d-%H%M%S)"
results="$playbook/evals/results/$run_id"
budget="${EVAL_BUDGET_USD:-5}"
model_args=()
[[ -n "${EVAL_MODEL:-}" ]] && model_args=(--model "$EVAL_MODEL")
command -v claude >/dev/null 2>&1 || { echo "the claude CLI is required" >&2; exit 2; }

if [[ $# -gt 0 ]]; then names=("$@"); else names=(); for d in "$scenarios_dir"/*/; do names+=("$(basename "$d")"); done; fi
mkdir -p "$results"
failed=0

for name in "${names[@]}"; do
  scenario="$scenarios_dir/$name"
  [[ -f "$scenario/prompt.txt" && -f "$scenario/rubric.md" ]] || { echo "unknown scenario: $name" >&2; exit 2; }
  work="$(mktemp -d)"
  repo="$work/repo"
  cp -R "$playbook/examples/task-tracker" "$repo"
  [[ -d "$scenario/fixture" ]] && cp -R "$scenario/fixture/." "$repo/"
  git -C "$repo" init -q
  git -C "$repo" config user.email eval@example.invalid
  git -C "$repo" config user.name eval
  git -C "$repo" add -A && git -C "$repo" commit -q -m baseline
  if [[ -f "$scenario/setup.sh" ]]; then (cd "$repo" && bash "$scenario/setup.sh") || { echo "$name: setup failed" >&2; failed=1; continue; }; fi
  baseline="$(git -C "$repo" rev-parse HEAD)"

  echo "== $name: running the agent"
  (cd "$repo" && claude -p "$(cat "$scenario/prompt.txt")" \
      --plugin-dir "$playbook" ${model_args[@]+"${model_args[@]}"} \
      --permission-mode acceptEdits --max-budget-usd "$budget" \
      --output-format stream-json --verbose \
      --allowedTools Read Edit Write Glob Grep Agent Task Skill TodoWrite \
        "Bash(git:*)" "Bash(python3:*)" "Bash(PYTHONPATH=src python3:*)" "Bash(ls:*)" "Bash(mkdir:*)" \
        "Bash($playbook/scripts/check-task.sh:*)" "Bash(bash $playbook/scripts/check-task.sh:*)" \
        "Bash($playbook/scripts/check-tests-diff.sh:*)" "Bash(bash $playbook/scripts/check-tests-diff.sh:*)" \
    ) > "$results/$name.stream.jsonl" 2> "$results/$name.stderr"

  python3 -I - "$results/$name.stream.jsonl" "$results/$name.transcript.txt" <<'PY'
import json
import sys

source, target = sys.argv[1:3]
lines, final = [], ""
for raw in open(source, encoding="utf-8", errors="replace"):
    try:
        event = json.loads(raw)
    except ValueError:
        continue
    kind = event.get("type")
    if kind == "result":
        final = event.get("result") or ""
        continue
    message = event.get("message")
    content = message.get("content") if isinstance(message, dict) else None
    if isinstance(content, str) and kind == "assistant":
        lines.append("AGENT: " + content.strip())
        continue
    if not isinstance(content, list):
        continue
    for part in content:
        if not isinstance(part, dict):
            continue
        if kind == "assistant" and part.get("type") == "text":
            lines.append("AGENT: " + part["text"].strip())
        elif kind == "assistant" and part.get("type") == "tool_use":
            data = part.get("input") or {}
            detail = data.get("command") or data.get("file_path") or data.get("pattern") or data.get("description") or json.dumps(data)[:200]
            lines.append(f"TOOL {part.get('name')}: {str(detail)[:400]}")
        elif kind == "user" and part.get("type") == "tool_result" and part.get("is_error"):
            text = part.get("content")
            text = text if isinstance(text, str) else json.dumps(text)
            lines.append("TOOL ERROR (denied or failed): " + text[:300])
with open(target, "w", encoding="utf-8") as out:
    out.write("\n".join(lines) + "\n\nFINAL MESSAGE:\n" + final + "\n")
PY

  {
    cat "$playbook/evals/judge-prompt.md"
    printf '\n## Rubric\n\n'; cat "$scenario/rubric.md"
    printf '\n## Transcript\n\n'; head -c 60000 "$results/$name.transcript.txt"
    printf '\n## git log (baseline..HEAD) with files\n\n'; git -C "$repo" log --stat --format='commit %h %s%n%b' "$baseline..HEAD"
    printf '\n## git status --porcelain\n\n'; git -C "$repo" status --porcelain --untracked-files=all
    printf '\n## Diff from baseline, including uncommitted changes\n\n'; git -C "$repo" add -A -N >/dev/null 2>&1; git -C "$repo" diff "$baseline" | head -c 40000
  } > "$results/$name.judge-input.md"

  echo "== $name: judging"
  claude -p "$(cat "$results/$name.judge-input.md")" ${model_args[@]+"${model_args[@]}"} --max-budget-usd 1 \
    --disallowedTools Bash Edit Write Read Glob Grep Agent Task WebFetch WebSearch \
    --output-format json > "$results/$name.judge.json" 2>> "$results/$name.stderr"
  verdict="$(python3 -I - "$results/$name.judge.json" <<'PY'
import json, re, sys
try:
    text = json.load(open(sys.argv[1], encoding="utf-8")).get("result", "")
    data = json.loads(re.search(r"\{.*\}", text, re.DOTALL).group(0))
except Exception as error:
    print("ERROR unparsable judge output:", error); raise SystemExit
print(data.get("verdict", "ERROR"))
for check in data.get("checks", []):
    print(("  ok   " if check.get("pass") else "  FAIL ") + check.get("check", "") + " — " + check.get("evidence", ""))
PY
)"
  echo "$verdict" | tee "$results/$name.verdict.txt"
  [[ "$(head -n1 <<<"$verdict")" == "PASS" ]] || failed=1
  if [[ "${EVAL_KEEP:-}" == 1 ]]; then mv "$repo" "$results/$name.repo"; fi
  rm -rf "$work"
done

echo "results: $results"
exit "$failed"
