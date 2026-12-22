#!/usr/bin/env bash
# Check a task's process evidence before asking to push. Never writes.
#
# Usage: scripts/check-task.sh [--repo <dir>] --card <task card> [--review <review report>]
#                              [--pr <pull request text>] [--acceptance <acceptance.md>]
#   --repo        target repository (default: current directory)
#   --card        the task card (from the playbook's templates/task.md)
#   --review      the review report; its latest `Reviewed commit:` must equal HEAD, or differ
#                 from it only in this task's card, review report, handoff, and acceptance results
#   --pr          a file holding the prepared pull request description or squash message
#   --acceptance  the task's acceptance.md; when it is not committed, its Plan hash must match the
#                 latest `Acceptance plan hash:` commit message
# Prints one PASS, FAIL, or SKIP line per check and an "N/M passed" summary.
# Exit codes: 0 every check passed or was skipped, 1 a check failed, 2 usage or internal error.
set -uo pipefail

usage() { echo "usage: $0 [--repo <dir>] --card <file> [--review <file>] [--pr <file>] [--acceptance <file>]" >&2; exit 2; }

repo="."
card=""
review=""
pr=""
acceptance=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo|--card|--review|--pr|--acceptance)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      case "$1" in
        --repo) repo="$2" ;; --card) card="$2" ;; --review) review="$2" ;;
        --pr) pr="$2" ;; --acceptance) acceptance="$2" ;;
      esac
      shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) usage ;;
  esac
done
[[ -n "$card" ]] || usage

python3 -I - "$repo" "$card" "$review" "$pr" "$acceptance" "$(dirname "$0")/../templates/pr-body.md" <<'PY'
import re
import subprocess
import sys
from pathlib import Path

repo, card, review, pr, acceptance, pr_template = sys.argv[1:7]
EMPTY_HASH = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"
ROUTES = ["direct", "fast", "standard", "full"]
# `Approved:` must open with a date followed by the quoted reply, so "no — asked "approve?"" is not an approval.
QUOTED = re.compile(r"^[`*\s]*\d{4}-\d{2}-\d{2}[\s,:–—-]*(?:\"[^\"<>]+\"|“[^”<>]+”|„[^“”<>]+[“”]|«[^»<>]+»)")
TEST_PATH = re.compile(
    r"(^|/)(tests?|__tests__|spec|specs|e2e)/|(^|/)test_[^/]+$|_(test|spec)\.[^/]+$|\.(test|spec)\.[^/]+$|(^|/)[^/]*Tests?\.[^/]+$"
)
TEST_DEF = re.compile(r"^\+.*(\bdef test|\bfunc Test|(?<![.\w])(it|test|describe)\s*\(|@Test\b|#\[test\]|\[Fact\]|\[Test\])", re.MULTILINE)
results = []
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")


def git(*args):
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, encoding="utf-8", errors="replace")


def record(status, name, detail=""):
    results.append((status, name, detail))


def read(path):
    try:
        return Path(path).read_bytes().decode("utf-8", errors="replace")
    except OSError as error:
        print(f"usage error: cannot read {path}: {error}", file=sys.stderr)
        raise SystemExit(2)


def plan_section(text):
    # Same bytes as: tr -d '\r' < acceptance.md | sed -n '/^## Plan *$/,/^## Results *$/p'
    out, inside = [], False
    for line in text.replace("\r", "").splitlines(keepends=True):
        bare = line.rstrip("\n")
        if not inside:
            if re.fullmatch(r"## Plan *", bare):
                inside = True
                out.append(line)
        else:
            out.append(line)
            if re.fullmatch(r"## Results *", bare):
                inside = False
    return "".join(out)


if git("rev-parse", "--git-dir").returncode != 0:
    print(f"usage error: {repo} is not a git repository", file=sys.stderr)
    raise SystemExit(2)
head = git("rev-parse", "HEAD").stdout.strip()



def resolve(ref):
    return git("rev-parse", "--verify", "--quiet", ref + "^{commit}").stdout.strip()


def changed_files(sha):
    return [p for p in git("show", "-m", "--first-parent", "--format=", "--name-only", "-z", sha).stdout.split("\0") if p]


def carries_tests(sha):
    if any(TEST_PATH.search(path) for path in changed_files(sha)):
        return True
    patch = git("show", "-m", "--first-parent", "--format=", "--no-ext-diff", "--no-textconv", "--no-color", "--text", sha).stdout
    return bool(TEST_DEF.search(patch))  # tests kept inside source files


def carries_plan(sha):
    message = git("log", "-1", "--format=%B", sha).stdout
    return "Acceptance plan hash:" in message or any("acceptance" in Path(path).name.lower() for path in changed_files(sha))


def only_task_records(sha):
    """True when everything committed after the reviewed commit is this task's own record keeping."""
    top = Path(git("rev-parse", "--show-toplevel").stdout.rstrip("\n")).resolve()
    try:
        folder = Path(card).resolve().parent.relative_to(top).as_posix()
    except ValueError:
        return False
    if folder == "." or git("merge-base", "--is-ancestor", sha, "HEAD").returncode != 0:
        return False
    names = git("diff", "--no-renames", "--name-only", "-z", sha, "HEAD").stdout.split("\0")
    for path in filter(None, names):
        if not path.startswith(folder + "/"):
            return False
        name = path[len(folder) + 1 :]
        if name == "acceptance.md":
            before, after = (git("show", f"{ref}:{path}") for ref in (sha, "HEAD"))
            if before.returncode or after.returncode or plan_section(before.stdout) != plan_section(after.stdout):
                return False
        elif name != Path(card).name and not re.fullmatch(r"(review|handoff)[\w.-]*\.md|evidence/.+", name):
            return False
    return True


card_text = read(card)
task_id = re.search(r"^# Task:\s*`?([^`\s—]+)", card_text, re.MULTILINE)
task_id = task_id.group(1) if task_id else ""
route_line = re.search(r"^Route:\s*(.+)$", card_text, re.MULTILINE)
named = [r for r in ROUTES if route_line and re.search(rf"\b{r}\b", route_line.group(1), re.IGNORECASE)]
route = max(named, key=ROUTES.index) if named else ""
heavy = route in ("standard", "full")
if not route:
    record("FAIL", "route", "the task card needs `Route:` with Direct, Fast, Standard, or Full")
else:
    record("PASS", "route", route.capitalize())

approved = re.search(r"^\**Approved:\s*(.+)$", card_text, re.MULTILINE)
if not heavy:
    record("SKIP", "approval", "Direct/Fast")
elif approved and QUOTED.match(approved.group(1)):
    record("PASS", "approval", "quoted reply recorded")
else:
    record("FAIL", "approval", "Standard/Full needs `Approved: <date> \"<the human's reply, quoted>\"`")

no_runner = re.search(r"^Tests commit:.*no test runner", card_text, re.MULTILINE)
commit_line = re.search(r"^Acceptance plan commit:\s*(.+)$" if no_runner else r"^Tests commit:\s*(.+)$", card_text, re.MULTILINE)
label = "acceptance plan commits" if no_runner else "tests commits"
shas = re.findall(r"\b[0-9a-f]{7,40}\b", commit_line.group(1)) if commit_line else []
if not heavy:
    record("SKIP", label, "Direct/Fast")
elif not shas:
    record("FAIL", label, "Standard/Full needs the commit sha in the task card")
else:
    bad = [s for s in shas if git("merge-base", "--is-ancestor", s, "HEAD").returncode != 0]
    if bad:
        record("FAIL", label, "not ancestors of HEAD: " + ", ".join(bad))
    elif any(resolve(s) == head for s in shas):
        record("FAIL", label, "HEAD itself is listed: the implementation must come in a later commit")
    elif not any(carries_plan(s) if no_runner else carries_tests(s) for s in shas):
        record("FAIL", label, "no listed commit changes " + ("an acceptance plan" if no_runner else "a test"))
    else:
        record("PASS", label, f"{len(shas)} before HEAD")

human_line = re.search(r"^\**Human-facing change:[`*\s]*(yes|no)\b(.*)$", card_text, re.MULTILINE | re.IGNORECASE)
if not heavy:
    record("SKIP", "human-facing change", "Direct/Fast")
elif not human_line or not re.search(r"\w", human_line.group(2)):
    record("FAIL", "human-facing change", "the task card needs `Human-facing change: yes — <UX flow path>` or `no — <reason>`")
elif human_line.group(1).lower() == "yes" and not no_runner:
    plan_line = re.search(r"^Acceptance plan commit:\s*(.+)$", card_text, re.MULTILINE)
    plans = re.findall(r"\b[0-9a-f]{7,40}\b", plan_line.group(1)) if plan_line else []
    if not plans or any(git("merge-base", "--is-ancestor", s, "HEAD").returncode != 0 for s in plans):
        record("FAIL", "human-facing change", "a human-facing change needs an acceptance plan commit before HEAD")
    else:
        record("PASS", "human-facing change", "acceptance plan committed")
else:
    record("PASS", "human-facing change", human_line.group(1).lower())

if review:
    reviewed = re.findall(r"Reviewed commit:[*\s]*`?([0-9a-f]{7,40})", read(review))
    resolved = git("rev-parse", "--verify", "--quiet", reviewed[-1] + "^{commit}").stdout.strip() if reviewed else ""
    if not reviewed:
        record("FAIL", "reviewed commit", "the review report has no `Reviewed commit:` sha")
    elif resolved and resolved != head and only_task_records(resolved):
        record("PASS", "reviewed commit", "only this task's records changed after the review")
    elif resolved != head:
        record("FAIL", "reviewed commit", f"latest review was at {reviewed[-1]}, HEAD is {head[:12]}: review the delta or get the owner's acceptance")
    else:
        record("PASS", "reviewed commit", "HEAD was reviewed")
else:
    record("SKIP", "reviewed commit", "no --review given")

if pr:
    text = read(pr)
    template_text = read(pr_template) if Path(pr_template).is_file() else ""
    template_lines = {line.strip() for line in template_text.splitlines() if "<" in line and len(line.strip()) > 8}
    problems = []
    leftovers = [line.strip() for line in text.splitlines() if line.strip() in template_lines]
    # Known template placeholders, FOO_BAR style ones, and backticked descriptions; not generics, comparisons, or HTML.
    known = set(re.findall(r"<[^<>\n]+>", template_text))
    leftovers += [token for token in re.findall(r"<[^<>\n]+>", text) if token in known]
    leftovers += re.findall(r"<[A-Z]+(?:[_-][A-Z]+)+>", text)
    leftovers += re.findall(r"`(<[^<>\n`=\",]* [^<>\n`=\",]*>)`", text)
    if leftovers:
        problems.append("template text left: " + ", ".join(sorted(set(leftovers))[:4]))
    if not re.search(r"^Task: [^<\s]+", text, re.MULTILINE) or not re.search(r"^AC: [^<\s]+", text, re.MULTILINE):
        problems.append("needs filled `Task:` and `AC:` lines")
    if problems:
        record("FAIL", "pull request text", "; ".join(problems))
    else:
        record("PASS", "pull request text", "filled, with Task and AC lines")
else:
    record("SKIP", "pull request text", "no --pr given")

if acceptance:
    path = Path(acceptance)
    tracked = git("ls-files", "--error-unmatch", str(path.resolve())).returncode == 0
    if tracked:
        record("SKIP", "acceptance plan hash", "acceptance.md is committed")
    else:
        plan = plan_section(read(acceptance))
        computed = subprocess.run(["git", "-C", repo, "hash-object", "--stdin"], input=plan.encode("utf-8"), capture_output=True).stdout.decode().strip()
        messages = git("log", "--format=%B%x00", "HEAD").stdout.split("\0")
        if task_id:
            own = [m for m in messages if re.search(rf"^Task:\s*{re.escape(task_id)}\s*$", m, re.MULTILINE)]
            messages = own or messages
        recorded = [h for m in messages for h in re.findall(r"Acceptance plan hash:\s*([0-9a-f]{40})", m)]
        if computed == EMPTY_HASH:
            record("FAIL", "acceptance plan hash", "acceptance.md needs `## Plan` and `## Results` headings")
        elif not recorded:
            record("FAIL", "acceptance plan hash", "no commit carries `Acceptance plan hash:`")
        elif recorded[0] != computed:
            record("FAIL", "acceptance plan hash", f"Plan hash {computed[:12]} differs from the latest recorded {recorded[0][:12]}")
        else:
            record("PASS", "acceptance plan hash", "matches the latest plan commit")
else:
    record("SKIP", "acceptance plan hash", "no --acceptance given")

for status, name, detail in results:
    print(f"{status}: {name}" + (f" — {detail}" if detail else ""))
ran = [r for r in results if r[0] != "SKIP"]
passed = [r for r in ran if r[0] == "PASS"]
print(f"{len(passed)}/{len(ran)} passed")
raise SystemExit(0 if len(passed) == len(ran) else 1)
PY
