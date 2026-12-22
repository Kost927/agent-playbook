#!/usr/bin/env bash
# Check a task's process evidence before the first implementation edit and before asking to push. Never writes, and runs nothing the target configures.
#
# Usage: scripts/check-task.sh [--repo <dir>] [--base <ref>] --card <task card> [--review <review report>]
#                              [--pr <pull request text>] [--acceptance <acceptance.md>]
#                              [--before-code]
#   --repo        target repository (default: current directory)
#   --base        branch the task started from (default: the card's `Base:`, then origin's default branch, main, or master)
#   --card        the task card (from the playbook's templates/task.md)
#   --review      the review report; required on Standard/Full unless the owner accepted HEAD without review
#   --pr          a file holding the prepared pull request description or squash message
#   --acceptance  the task's acceptance.md
#   --before-code  the gate before the first implementation edit: the tests and plan commits may be HEAD, nothing but
#                 tests and records may follow them, and no review is expected yet
# Checks, on Standard/Full unless noted:
#   route                a route is named (every route)
#   approval             `Approved:` holds a date and the human's quoted reply
#   tests commits        a listed commit adds or changes tests, belongs to this task, and implementation follows it;
#                        with no test runner, the same for the acceptance plan commits
#   human-facing change  answered; for `yes` the UX flow exists and an acceptance plan commit precedes HEAD
#   reviewed commit      the latest `Reviewed commit:` in the report, or `Accepted without review: <sha> <date> "<reply>"`
#                        in the card, is HEAD or differs from it only in this task's records: the card, acceptance
#                        Results, evidence/, and files beside the card named review*, *-review*, reviews/, handoff*,
#                        pull-request*, pr*, or squash*
#   pull request text    no template text is left, and `Task:` and `AC:` lines are filled (every route)
#   acceptance plan      the Plan equals the one in the latest listed plan commit, or its hash equals the latest
#                        recorded `Acceptance plan hash:` when acceptance.md is not committed (every route)
# It cannot tell whether the tests are good or a stub holds behavior; the reviewer does.
# Prints one PASS, FAIL, or SKIP line per check and an "N/M passed" summary.
# Exit codes: 0 every check passed or was skipped, 1 a check failed, 2 usage or internal error.
set -uo pipefail

usage() { echo "usage: $0 [--repo <dir>] [--base <ref>] --card <file> [--review <file>] [--pr <file>] [--acceptance <file>] [--before-code]" >&2; exit 2; }

repo="."
base=""
card=""
review=""
pr=""
acceptance=""
before_code=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo|--base|--card|--review|--pr|--acceptance)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || usage
      case "$1" in
        --repo) repo="$2" ;; --base) base="$2" ;; --card) card="$2" ;; --review) review="$2" ;;
        --pr) pr="$2" ;; --acceptance) acceptance="$2" ;;
      esac
      shift 2 ;;
    --before-code) before_code=1; shift ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) usage ;;
  esac
done
[[ -n "$card" ]] || usage

python3 -X utf8 -I - "$(dirname "$0")" "$repo" "$base" "$card" "$review" "$pr" "$acceptance" "$before_code" <<'PY'
import functools
import re
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
from agent_tests import DEFINITION, PROSE, changed_lines, is_test_path

repo, base_ref, card, review, pr, acceptance, before_code = sys.argv[2:9]
pr_template = Path(sys.argv[1]) / ".." / "templates" / "pr-body.md"
ROUTES = ["direct", "fast", "standard", "full"]
SHA = r"(?<![0-9a-zA-Z])[0-9a-fA-F]{7,64}(?![0-9a-zA-Z])"
TIME = r"(?:[T ]\d{1,2}:\d{2}(?::\d{2})?(?:\s*(?:Z|[A-Z]{2,4}|[+-]\d{2}:?\d{2}))?)?"
# A date followed by the quoted reply, so "no — asked "approve?"" is not an approval, nor is the template's "<reply>".
QUOTED = re.compile(r"^[`*\s]*\d{4}-\d{2}-\d{2}" + TIME + r"[\s,:–—-]*[\"“„«'‘](?!\s*<[^<>]*>\s*[\"”“»'’])[^\"”“»]*\w[^\"”“»]*[\"”“»'’]")
RECORD = re.compile(r"((review|handoff|pull-request|pr|squash)([-_.][\w.-]*)?|[\w.-]*[-_](review|handoff)([-_][\w.-]*)?)\.md|(evidence|reviews?|handoffs?)/.+")
# `<button disabled>` in a description is a tag, not a placeholder.
BARE_ATTRIBUTES = set("async autofocus checked controls defer disabled hidden inert loop multiple muted novalidate open readonly required reversed selected".split())
results = []
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")


@functools.lru_cache(maxsize=None)
def git(*args):
    # The target's own settings must not run a program or change what is reported.
    safe = ["--literal-pathspecs", "-c", "core.fsmonitor=false", "-c", "log.showSignature=false", "-c", "diff.noprefix=false"]
    return subprocess.run(["git", *safe, "-C", repo, *args], capture_output=True, encoding="utf-8", errors="replace")


def record(status, name, detail=""):
    results.append((status, name, detail))


def read(path):
    try:
        return Path(path).read_bytes().decode("utf-8", errors="replace").replace("\r", "")
    except OSError as error:
        print(f"usage error: cannot read {path}: {error}", file=sys.stderr)
        raise SystemExit(2)


def fields(text, name):
    """Values of `Name: value` lines; the name may be bold or a list item, and an empty value stays empty."""
    return [value.strip() for value in re.findall(rf"^[ \t]*(?:[-*][ \t]+)?\**{name}(?:\**:|:\**)\**[ \t]*(.*)$", text, re.MULTILINE | re.IGNORECASE)]


def field(text, name):
    return next(iter(fields(text, name)), "")


def shas_in(values):
    return list(dict.fromkeys(sha.lower() for value in values for sha in re.findall(SHA, value)))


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
top = Path(git("rev-parse", "--show-toplevel").stdout.rstrip("\n")).resolve()


def resolve(ref):
    return git("rev-parse", "--verify", "--quiet", ref + "^{commit}").stdout.strip()


def is_ancestor(old, new="HEAD"):
    return git("merge-base", "--is-ancestor", old, new).returncode == 0


def in_repo(path):
    """The path relative to the repository root, or None when it lies outside."""
    try:
        return Path(path).resolve().relative_to(top).as_posix()
    except ValueError:
        return None


card_path = in_repo(card)
folder = card_path.rpartition("/")[0] if card_path else ""
named_records = {in_repo(path) for path in (card, review, pr) if path} - {None}


def paths_between(old, new="HEAD"):
    """Every path that differs, submodules included; None when git cannot tell."""
    names = git("diff", "--no-ext-diff", "--no-renames", "--ignore-submodules=none", "--name-only", "-z", old, new)
    return None if names.returncode else [path for path in names.stdout.split("\0") if path]


def not_a_record(sha):
    """The first path changed after the commit that is not this task's own record; None when there is none."""
    changed = paths_between(sha)
    if changed is None:
        return "an unreadable diff"
    for path in changed:
        if path in named_records:
            continue
        if not folder or not path.startswith(folder + "/"):
            return path
        name = path[len(folder) + 1 :]
        if name == "acceptance.md":
            before, after = (git("cat-file", "blob", f"{ref}:{path}") for ref in (sha, "HEAD"))
            if before.returncode or after.returncode or plan_section(before.stdout) != plan_section(after.stdout):
                return f"{path} (its Plan)"
        elif not RECORD.fullmatch(name):
            return path
    return None


def base_commit():
    """Where this task's branch left its base, or "" when that is unknown or HEAD is on the base itself."""
    if base_ref and not resolve(base_ref):
        print(f"usage error: unknown --base {base_ref!r}", file=sys.stderr)
        raise SystemExit(2)
    recorded = field(card_text, "Base").strip("`* ").split(" ")[0].strip("`")
    for ref in [base_ref] if base_ref else [recorded, f"origin/{recorded}", "refs/remotes/origin/HEAD", "refs/remotes/origin/main", "refs/remotes/origin/master", "refs/heads/main", "refs/heads/master"]:
        if ref and not ref.startswith("-") and resolve(ref):
            fork = git("merge-base", ref, "HEAD").stdout.strip()
            return "" if fork == head else fork
    return ""


def changed_files(sha):
    names = git("show", "-m", "--first-parent", "--format=", "--diff-filter=d", "--name-only", "-z", sha).stdout
    return [path.lstrip("\n") for path in names.split("\0") if path.strip("\n")]


def before_task(sha):
    """The parent of this task's oldest commit up to sha, found by the `Task:` line, when the base branch is unknown."""
    log = git("log", "--first-parent", "--format=%H%n%B%x00", sha).stdout.split("\0")
    own = [entry.split()[0] for entry in log if task_id and re.search(rf"^Task:\s*{re.escape(task_id)}\s*$", entry, re.MULTILINE)]
    oldest = own[-1] if own else sha
    return resolve(oldest + "^") or git("hash-object", "-t", "tree", "/dev/null").stdout.strip()


def carries_tests(sha):
    files = [path for path in changed_files(sha) if not PROSE.search(path)]
    if any(is_test_path(path) for path in files):
        return True
    if not files:
        return False
    patch = git("show", "-m", "--first-parent", "--format=", "--no-ext-diff", "--no-textconv", "--no-color", "--text", sha, "--", *files).stdout
    return any(DEFINITION.search(line) for line in changed_lines(patch)[1])  # tests kept inside source files


def carries_plan(sha):
    message = git("log", "-1", "--format=%B", sha).stdout
    return "Acceptance plan hash:" in message or any("acceptance" in Path(path).name.lower() for path in changed_files(sha))


def commit_problem(shas, carries, what):
    """Why the listed commits do not show that tests or the plan came first; None when they do."""
    if not shas:
        return "Standard/Full needs the commit sha in the task card"
    missing = [sha for sha in shas if not resolve(sha)]
    if missing:
        return "not in this clone (a wrong sha, or a shallow clone): " + ", ".join(missing)
    outside = [sha for sha in shas if not is_ancestor(sha)]
    if outside:
        return "not ancestors of HEAD: " + ", ".join(outside)
    if not before_code and any(resolve(sha) == head for sha in shas):
        return "HEAD itself is listed: the implementation must come in a later commit"
    good = [sha for sha in shas if carries(sha)]
    if not good:
        return f"no listed commit changes {what}"
    base = base_commit()
    if base and all(is_ancestor(sha, base) for sha in good):
        return "the listed commits are already in the base branch, so they are not this task's"
    first = next(sha for sha in good if all(is_ancestor(sha, other) or not is_ancestor(other, sha) for other in good))
    later = [path for path in paths_between(first) or [] if not is_own(path)]
    if before_code:
        return f"{later[0]} changed after {first[:12]}: implementation is already committed" if later else None
    if not later:
        with_it = [path for path in paths_between(base or before_task(first), first) or [] if not is_own(path)]
        if with_it:
            return f"nothing but tests and records changed after {first[:12]}, and {with_it[0]} changed with or before it: the implementation must come in a later commit"
    return None


def is_own(path):
    """Tests, task records, and playbook documents: not implementation."""
    return is_test_path(path) or path in named_records or path.startswith("docs/agent/") or bool(folder and path.startswith(folder + "/"))


def ux_flow_missing(answer):
    """The UX flow path named after `yes`, when it names a file that does not exist."""
    if "://" in answer:
        return ""
    words = re.sub(r"[`<>\[\]()]", " ", answer).split()
    places = [top, *([Path(card).resolve().parent] + [p for p in Path(card).resolve().parents if top in p.parents])]
    for start in range(len(words)):
        for end in range(len(words), start, -1):
            name = " ".join(words[start:end]).rstrip(".,;")
            if name and any((place / name).is_file() for place in places):
                return ""
    return " ".join(words).lstrip("—–-: ") or "no path"


card_text = read(card)
task_id = re.search(r"^# Task:\s*`?([^`\s—]+)", card_text, re.MULTILINE)
task_id = task_id.group(1) if task_id else ""
route_text = field(card_text, "Route")
# Words after the route are a comment, unless they say that the route was raised.
if not re.search(r"escalat|raised|upgrad|→|->", route_text, re.IGNORECASE):
    route_text = re.split(r"\s[—–-]\s|[(;,]", route_text)[0]
named = [] if "|" in route_text else [r for r in ROUTES if re.search(rf"\b{r}\b", route_text, re.IGNORECASE)]
route = max(named, key=ROUTES.index) if named else ""
heavy = route in ("standard", "full")
if not route:
    record("FAIL", "route", "the task card needs `Route:` with Direct, Fast, Standard, or Full")
else:
    record("PASS", "route", route.capitalize())

if not heavy:
    record("SKIP", "approval", "Direct/Fast")
elif QUOTED.match(field(card_text, "Approved")):
    record("PASS", "approval", "quoted reply recorded")
else:
    record("FAIL", "approval", "Standard/Full needs `Approved: <date> \"<the human's reply, quoted>\"`")

no_runner = any(re.search("no test runner", value, re.IGNORECASE) for value in fields(card_text, "Tests commit"))
plan_shas = shas_in(fields(card_text, "Acceptance plan commit"))
label = "acceptance plan commits" if no_runner else "tests commits"
if not heavy:
    record("SKIP", label, "Direct/Fast")
else:
    shas = plan_shas if no_runner else shas_in(fields(card_text, "Tests commit"))
    problem = commit_problem(shas, carries_plan if no_runner else carries_tests, "an acceptance plan" if no_runner else "a test")
    record("FAIL" if problem else "PASS", label, problem or f"{len(shas)} {'ready' if before_code else 'before the implementation'}")

human = re.match(r"[`*\s]*(yes|no)\b(.*)$", field(card_text, "Human-facing change"), re.IGNORECASE)
if not heavy:
    record("SKIP", "human-facing change", "Direct/Fast")
elif not human or not re.search(r"\w", human.group(2)):
    record("FAIL", "human-facing change", "the task card needs `Human-facing change: yes — <UX flow path>` or `no — <reason>`")
elif human.group(1).lower() == "no":
    record("PASS", "human-facing change", "no")
else:
    missing = ux_flow_missing(human.group(2))
    before = [sha for sha in plan_shas if resolve(sha) and (before_code or resolve(sha) != head) and is_ancestor(sha)]
    if missing:
        record("FAIL", "human-facing change", f"the UX flow does not exist: {missing}")
    elif len(before) != len(plan_shas) or not any(carries_plan(sha) for sha in before):
        record("FAIL", "human-facing change", "a human-facing change needs an acceptance plan commit before " + ("the first implementation edit" if before_code else "HEAD"))
    else:
        record("PASS", "human-facing change", "UX flow exists, acceptance plan committed")

reviewed = []
if review:
    review_text = read(review)
    reviewed = re.findall(r"Reviewed commit(?:\**:|:\**)[*\s]*[`\[]*(" + SHA + ")", review_text, re.IGNORECASE)
    reviewed += re.findall(r"^\|[ \t*]*Reviewed commit[ \t*:]*\|[ \t`\[]*(" + SHA + ")", review_text, re.MULTILINE | re.IGNORECASE)
accepted = ""
for value in fields(card_text, "Accepted without review"):
    match = re.match(r"[`*\[\s]*(" + SHA + r")[`*\]\s,:–—-]*(.*)$", value)
    if match and QUOTED.match(match.group(2)):
        accepted = match.group(1)
problem = ""
for sha, exact, later in ((reviewed[-1] if reviewed else "", "HEAD was reviewed", "only this task's records changed after the review"),
                          (accepted, "the owner accepted HEAD without review", "the owner accepted it without review, and only this task's records changed since")):
    commit = resolve(sha) if sha else ""
    if not sha:
        continue
    if not commit or not is_ancestor(commit):
        problem = problem or f"{sha} is not an ancestor of HEAD {head[:12]}"
        continue
    foreign = None if commit == head else not_a_record(commit)
    if not foreign:
        record("PASS", "reviewed commit", exact if commit == head else later)
        break
    problem = f"{foreign} changed after {sha[:12]}: review the delta and add its `Reviewed commit:` line, or record the owner's quoted acceptance as `Accepted without review:` in the card"
else:
    if problem:
        record("FAIL", "reviewed commit", problem)
    elif review:
        record("FAIL", "reviewed commit", "the review report has no `Reviewed commit:` sha")
    elif before_code:
        record("SKIP", "reviewed commit", "not expected before the implementation")
    elif heavy:
        record("FAIL", "reviewed commit", "Standard/Full needs --review <review report>")
    else:
        record("SKIP", "reviewed commit", "no --review given")

if pr:
    text = read(pr)
    template_text = read(pr_template) if pr_template.is_file() else ""
    template_lines = {line.strip() for line in template_text.splitlines() if "<" in line and len(line.strip()) > 8}
    known = set(re.findall(r"<[^<>\n]+>", template_text))
    leftovers = {line.strip() for line in text.splitlines() if line.strip() in template_lines}
    for token in re.findall(r"<[^<>\n]+>", text):
        inner = token[1:-1]
        if re.fullmatch(r"[A-Z]+(?:[_-][A-Z]+)+", inner):
            leftovers.add(token)
        elif " " in inner and token in known:
            leftovers.add(token)
        elif f"`{token}`" in text and " " in inner and not re.search(r"[=\",]|/$", inner) and not set(inner.lower().split()[1:]) <= BARE_ATTRIBUTES:
            leftovers.add(token)
    problems = []
    if leftovers:
        problems.append("template text left: " + ", ".join(sorted(leftovers)[:4]))
    if not re.search(r"^Task: [^<\s]+", text, re.MULTILINE) or not re.search(r"^AC: [^<\s]+", text, re.MULTILINE):
        problems.append("needs filled `Task:` and `AC:` lines")
    record("FAIL" if problems else "PASS", "pull request text", "; ".join(problems) or "filled, with Task and AC lines")
else:
    record("SKIP", "pull request text", "no --pr given")

if acceptance:
    plan = plan_section(read(acceptance))
    name = in_repo(acceptance)
    committed = bool(name) and git("cat-file", "-e", f"HEAD:{name}").returncode == 0
    versions = [sha for sha in plan_shas if resolve(sha) and is_ancestor(sha) and name and git("cat-file", "-e", f"{sha}:{name}").returncode == 0]
    if not re.search(r"^## Results *$", plan, re.MULTILINE):
        record("FAIL", "acceptance plan", "acceptance.md needs `## Plan` and `## Results` headings")
    elif committed and versions:
        latest = next(sha for sha in versions if all(is_ancestor(other, sha) for other in versions))
        same = plan_section(git("cat-file", "blob", f"{latest}:{name}").stdout) == plan
        record("PASS" if same else "FAIL", "acceptance plan", f"{'unchanged since' if same else 'the Plan differs from the one in'} {latest[:12]}")
    elif committed:
        record("SKIP", "acceptance plan", "acceptance.md is committed, and the card lists no plan commit that holds it")
    else:
        computed = subprocess.run(["git", "-C", repo, "hash-object", "--stdin"], input=plan.encode("utf-8"), capture_output=True).stdout.decode().strip()
        messages = git("log", "--format=%B%x00", "HEAD").stdout.split("\0")
        if task_id:
            own = [m for m in messages if re.search(rf"^Task:\s*{re.escape(task_id)}\s*$", m, re.MULTILINE)]
            messages = own or messages
        recorded = [h for m in messages for h in re.findall(r"Acceptance plan hash:[`*\s]*([0-9a-f]{40,64})", m)]
        if not recorded:
            record("FAIL", "acceptance plan", "no commit carries `Acceptance plan hash:`")
        elif recorded[0] != computed:
            record("FAIL", "acceptance plan", f"Plan hash {computed[:12]} differs from the latest recorded {recorded[0][:12]}")
        else:
            record("PASS", "acceptance plan", "hash matches the latest plan commit")
else:
    record("SKIP", "acceptance plan", "no --acceptance given")

for status, name, detail in results:
    print(f"{status}: {name}" + (f" — {detail}" if detail else ""))
ran = [r for r in results if r[0] != "SKIP"]
passed = [r for r in ran if r[0] == "PASS"]
print(f"{len(passed)}/{len(ran)} passed")
raise SystemExit(0 if len(passed) == len(ran) else 1)
PY
