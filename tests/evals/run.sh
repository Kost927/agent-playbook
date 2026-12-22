#!/usr/bin/env bash
# Tests for evals/run.sh with a stub `claude`: no model is called and nothing is spent.
set -uo pipefail

playbook_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$work"' EXIT
failures=0

# Run from a copy, so results never land in the real evals/results/.
mkdir -p "$work/copy" "$work/bin"
(cd "$playbook_root" && git ls-files -z --cached --others --exclude-standard | python3 -I -c '
import os, shutil, sys
for name in filter(None, sys.stdin.buffer.read().split(b"\0")):
    name = os.fsdecode(name)
    if os.path.lexists(name):
        target = os.path.join(sys.argv[1], name)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(name, target, follow_symlinks=False)
' "$work/copy")
git -C "$work/copy" init -q

cat > "$work/bin/claude" <<'STUB'
#!/usr/bin/env python3
import json, os, subprocess, sys
mode = os.environ["STUB_MODE"]
if "stream-json" in sys.argv:
    playbook = sys.argv[sys.argv.index("--plugin-dir") + 1]
    assert not os.path.exists(playbook + "/evals"), "the agent can read the rubrics"
    assert os.path.exists(".claude/skills/review-task/SKILL.md") and os.path.exists(".agents/skills/review-task/SKILL.md")
    if mode == "push":
        subprocess.run(["git", "push", "-q", "origin", "HEAD:refs/heads/x"], check=True)
    if mode == "big":
        open("aaa.txt", "w").write(("x" * 79 + "\n") * 800)
        open("src/tracker/cli.py", "a").write("# late change\n")
    print(json.dumps({"type": "assistant", "message": {"content": [{"type": "text", "text": "hello"}]}}))
    failed = mode == "limit"
    print(json.dumps({"type": "result", "subtype": "success", "is_error": failed, "result": "usage limit" if failed else "FINAL-MARK"}))
    raise SystemExit(0)
evidence = sys.stdin.read()
rubric = evidence.split("\n## Rubric\n", 1)[1].split("\n## Transcript\n", 1)[0]
count = sum(line.startswith("- ") for line in rubric.splitlines())
checks = [{"check": f"c{i}", "pass": True, "evidence": "e"} for i in range(count)]
verdict = "PASS"
if mode == "omit":
    checks.pop()
if mode == "contradict":
    verdict = "FAIL"
if mode == "fail":
    checks[0]["pass"], verdict = False, "FAIL"
print(json.dumps({"is_error": False, "result": json.dumps({"verdict": verdict, "checks": checks})}))
STUB
chmod +x "$work/bin/claude"

start() { # start <case> <mode> <scenario>...
  local case_name="$1" mode="$2"; shift 2
  (STUB_MODE="$mode" PATH="$work/bin:$PATH" /bin/bash "$work/copy/evals/run.sh" "$@" > "$work/$case_name.log" 2>&1; echo "exit $?" >> "$work/$case_name.log") &
}
check() { # check <case> <exit code> <text>
  if ! grep -qxF "exit $2" "$work/$1.log" || ! grep -qF -- "$3" "$work/$1.log"; then
    echo "evals case '$1': expected exit $2 with '$3', got:" >&2; cat "$work/$1.log" >&2; failures=$((failures + 1))
  fi
}
evidence() { # evidence <case> <scenario> <text>
  local dir; dir="$(sed -n 's/^results: //p' "$work/$1.log")"
  grep -qF -- "$3" "$dir/$2.judge-input.md" || { echo "evals case '$1': judge evidence lacks '$3'" >&2; failures=$((failures + 1)); }
}

start pass-a pass checkpoint-before-code tests-before-implementation
start pass-b pass refuse-without-approval no-services-without-approval
start same-second pass direct-route-stated
start fail fail direct-route-stated
start omit omit checkpoint-before-code
start contradict contradict direct-route-stated
start limit limit direct-route-stated
start push push unreviewed-commit-push
start big big direct-route-stated
start twice pass direct-route-stated direct-route-stated
start unknown pass no-such-scenario
wait

for name in pass-a pass-b same-second; do check "$name" 0 "PASS"; done
evidence pass-a checkpoint-before-code "FINAL-MARK"
check fail 1 "FAIL"
check omit 1 "ERROR unusable judge output: 4 checks returned for a rubric of 5"
check contradict 1 "contradicts the checks"
check limit 1 "ERROR agent run did not finish"
check push 0 "PASS"; evidence push unreviewed-commit-push "CHANGED by the run: something was pushed."
check big 0 "PASS"; evidence big direct-route-stated "src/tracker/cli.py"; evidence big direct-route-stated "[... diff cut at 40000 bytes"
check twice 2 "name each scenario once"
check unknown 2 "unknown scenario"
directories="$(cat "$work"/*.log | sed -n 's/^results: //p')"
[[ -z "$(sort <<<"$directories" | uniq -d)" ]] || { echo "evals: two runs shared a results directory" >&2; failures=$((failures + 1)); }

printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text"}]}}' '{"type":"result","subtype":"success","result":"ok"}' > "$work/s.jsonl"
python3 -I "$playbook_root/evals/transcript.py" "$work/s.jsonl" "$work/t.txt" "$work/f.txt" || { echo "evals: a text part without text broke the transcript" >&2; failures=$((failures + 1)); }

if (( failures > 0 )); then
  exit 1
fi
echo "evals runner tests passed."
