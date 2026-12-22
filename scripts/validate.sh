#!/usr/bin/env bash
set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repository_root"

required_files=(
  README.md
  bootstrap.md
  greenfield.md
  onboarding.md
  audit.md
  workflow.md
  integrations.md
  docs/flow.html
  .claude-plugin/marketplace.json
  .claude-plugin/plugin.json
  .agents/plugins/marketplace.json
  plugin/commands/start.md
  scripts/check-task.sh
  scripts/sync-stop-rules.py
  scripts/agent_tests.py
  templates/stop-rules.md
  evals/run.sh
  evals/transcript.py
  evals/judge-prompt.md
  evals/README.md
  .cursor-plugin/plugin.json
  .codex-plugin/plugin.json
  plugin/commands/update.md
  templates/skills/initialize-agent-workflow/SKILL.md
  templates/skills/execute-task-workflow/SKILL.md
  templates/skills/review-task/SKILL.md
  plugin/skills/agent-playbook/SKILL.md
  roles/implementer.md
  roles/reviewer.md
  roles/acceptance-tester.md
  templates/acceptance.md
  profiles/capability-workstreams.md
  templates/local-workflow.md
  templates/project-map.md
  templates/capability-map.md
  templates/integration-map.md
  templates/specification.md
  templates/task.md
  templates/handoff.md
  templates/review-report.md
  templates/product-brief.md
  templates/adr.md
  templates/agents-entry.md
  templates/claude-entry.md
  templates/pr-body.md
  templates/ux-flow.md
  templates/architecture.md
)

for file in "${required_files[@]}"; do
  if [[ ! -f "$file" ]]; then
    echo "Missing required file: $file" >&2
    exit 1
  fi
done

python3 - "$repository_root" <<'PY'
import re
import sys
from pathlib import Path
from urllib.parse import unquote

root = Path(sys.argv[1])
link_pattern = re.compile(r"(?<!!)\[[^]]+\]\(([^)]+)\)")
errors = []
anchors = {}


def anchors_of(path):
    """GitHub's heading anchors for a Markdown file."""
    if path not in anchors:
        found, counts = set(), {}
        body = re.sub(r"^(```|~~~).*?^\1", "", path.read_text(encoding="utf-8"), flags=re.DOTALL | re.MULTILINE)
        for heading in re.findall(r"^#{1,6}\s+(.+?)\s*#*$", body, re.MULTILINE):
            heading = re.sub(r"\[([^]]*)\]\([^)]*\)", r"\1", heading)
            slug = re.sub(r"[^\w\- ]", "", heading.lower()).replace(" ", "-")
            found.add(f"{slug}-{counts[slug]}" if slug in counts else slug)
            counts[slug] = counts.get(slug, 0) + 1
        anchors[path] = found
    return anchors[path]


for document in sorted(root.rglob("*.md")):
    if ".git" in document.parts or ".superpowers" in document.parts or any(document.is_relative_to(root / local) for local in ("evals/results", "docs/superpowers")):
        continue
    text = document.read_text(encoding="utf-8")
    for raw_target in link_pattern.findall(text):
        target = raw_target.strip().split(maxsplit=1)[0].strip("<>")
        if target.startswith(("http://", "https://", "mailto:")):
            continue
        if target.startswith("#"):
            if target[1:] not in anchors_of(document):
                errors.append(f"{document.relative_to(root)}: missing anchor: {target}")
            continue
        path_text = unquote(target.split("#", 1)[0])
        if not path_text:
            continue
        resolved = (document.parent / path_text).resolve()
        try:
            resolved.relative_to(root.resolve())
        except ValueError:
            errors.append(f"{document.relative_to(root)}: link escapes repository: {target}")
            continue
        if not resolved.exists():
            errors.append(f"{document.relative_to(root)}: missing link target: {target}")
        elif "#" in target and resolved.suffix == ".md" and target.split("#", 1)[1] not in anchors_of(resolved):
            errors.append(f"{document.relative_to(root)}: missing anchor: {target}")

for skill_file in sorted((root / "templates" / "skills").glob("*/SKILL.md")):
    text = skill_file.read_text(encoding="utf-8")
    frontmatter = re.match(r"\A---\n(.*?)\n---\n", text, re.DOTALL)
    if not frontmatter:
        errors.append(f"{skill_file.relative_to(root)}: missing YAML frontmatter")
        continue
    fields = {}
    for line in frontmatter.group(1).splitlines():
        if ":" in line and not line.startswith((" ", "\t")):
            key, value = line.split(":", 1)
            fields[key.strip()] = value.strip()
    expected_name = skill_file.parent.name
    if fields.get("name") != expected_name:
        errors.append(
            f"{skill_file.relative_to(root)}: name must match folder {expected_name!r}"
        )
    if not fields.get("description"):
        errors.append(f"{skill_file.relative_to(root)}: missing description")
    if re.search(r"TODO|PLACEHOLDER|Example Skill|\[TBD\]", text, re.IGNORECASE):
        errors.append(f"{skill_file.relative_to(root)}: unfinished scaffold placeholder")

if "(greenfield.md)" not in (root / "bootstrap.md").read_text(encoding="utf-8"):
    errors.append("bootstrap.md: must link greenfield.md")

for map_name in ("templates/project-map.md", "templates/capability-map.md"):
    if "planned | verified" not in (root / map_name).read_text(encoding="utf-8"):
        errors.append(f"{map_name}: missing planned/verified status")

greenfield_rules = {
    "bootstrap.md": ["match the stack ADR", "do not count against greenfield", "continue from step 3", "handled by the greenfield interview", "Re-check `proposed` ADRs", "Do not silently delete"],
    "greenfield.md": ["do not count against greenfield", "docs/agent/tasks/", "stack ADR being accepted", "bootstrap update mode has been run"],
    "templates/local-workflow.md": ["docs/agent/tasks/"],
    "templates/project-map.md": ["planned | verified | unknown"],
    "templates/capability-map.md": ["planned | verified | unknown", "traced to the product brief"],
}
for rule_file, phrases in greenfield_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing greenfield rule: {phrase}")

question_rules = {
    "workflow.md": ["## Questions and checkpoints", "look first", "recommended option first", "list assumptions in the final report", "wait for approval", "new checkpoint", "Decisions table", "before writing tests or implementation code", "stop editing", "run the Standard/Full checkpoint"],
    "templates/specification.md": ["## Assumptions"],
    "templates/local-workflow.md": ["Questions and checkpoints", "new checkpoint", "wait for approval", "look first", "stop editing", "affected units", "before writing tests or implementation code"],
    "templates/skills/execute-task-workflow/SKILL.md": ["Questions and checkpoints", "docs/agent/workflow.md"],
    "roles/implementer.md": ["Questions and checkpoints"],
}
for rule_file, phrases in question_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing question rule: {phrase}")

discovery_rules = {
    "bootstrap.md": ["@AGENTS.md", "only when other content of the same file changes", "sibling", "is a symlink to `AGENTS.md`", "every managed `AGENTS.md`", "points to `docs/agent/workflow.md`", "always records the pinned playbook revision"],
    "templates/project-map.md": ["only when this file's facts change"],
    "templates/capability-map.md": ["only when this file's facts change"],
    "templates/integration-map.md": ["only when this file's facts change"],
    "templates/local-workflow.md": ["only when this file's facts change", "always tracks the pinned playbook"],
    "templates/skills/initialize-agent-workflow/SKILL.md": [".claude/skills/", "byte-identical"],
    "README.md": [".claude/skills/", "@AGENTS.md"],
}
discovery_rules["bootstrap.md"] += [".claude/skills/<skill-name>/SKILL.md", "byte-identical", "symlink"]
for rule_file, phrases in discovery_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing discovery rule: {phrase}")

trial_rules = {
    "bootstrap.md": ["directory the user names", "already present", "templates/agents-entry.md", "target repository `HEAD`", "URL or local path"],
    "templates/project-map.md": ["none found"],
    "profiles/capability-workstreams.md": ["escalation trigger"],
    "README.md": ["for Claude Code, Codex, and Cursor"],
}
for rule_file, phrases in trial_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing trial rule: {phrase}")
if "<TASK_ARTIFACTS_PATH>" in (root / "templates/local-workflow.md").read_text(encoding="utf-8"):
    errors.append("templates/local-workflow.md: TASK_ARTIFACTS_PATH placeholder must be replaced by the default path")

context_rules = {
    "workflow.md": ["## Context and models", "artifacts on disk", "context isolation", "implementer's narrative", "deep", "different model family", "session default", "record the approval", "On Standard and Full routes, tests come from a different context"],
    "templates/local-workflow.md": ["Human-facing change", "Context and models", "artifacts on disk", "different model family", "| Role | Tier | Model |", "never guess model names", "return to the artifacts", "record the approval"],
    "bootstrap.md": ["keep the repository's model roster"],
    "templates/review-report.md": ["Implementer: ", "Reviewer: "],
    "templates/handoff.md": ["Start a fresh session"],
    "roles/reviewer.md": ["Context and models"],
    "roles/implementer.md": ["Context and models"],
    "templates/skills/review-task/SKILL.md": ["Context and models"],
    "templates/skills/execute-task-workflow/SKILL.md": ["Context and models"],
}
local_template = (root / "templates/local-workflow.md").read_text(encoding="utf-8")
if local_template.find("| Role | Tier | Model |") < local_template.find("<!-- agent-playbook:end -->"):
    errors.append("templates/local-workflow.md: model roster must be repository-owned, below the managed block")
for heading in ("## Languages\n", "## Local additions\n"):
    if not 0 <= local_template.find(heading) < local_template.find("<!-- agent-playbook:start -->"):
        errors.append(f"templates/local-workflow.md: {heading.strip()} must come before the managed block, where Direct and Fast tasks read it")
for rule_file, phrases in context_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing context rule: {phrase}")

process_rules = {
    "templates/local-workflow.md": ["git clone --depth 1 --branch <revision>", "full 40 characters", "ask the human before recording", "split into phases", "final fresh-context review of the whole branch", "Acceptance plan hash"],
    "templates/acceptance.md": ["git hash-object --stdin"],
    "workflow.md": ["read-only clone at the pinned revision", "split into phases", "final fresh-context review of the whole branch", "templates/acceptance.md"],
    "templates/skills/review-task/SKILL.md": ["ask the human before recording", "whole branch", "Acceptance plan hash"],
    "bootstrap.md": ["full 40-character commit SHA"],
    "roles/reviewer.md": ["ask the human before recording", "Acceptance plan hash"],
    "templates/skills/execute-task-workflow/SKILL.md": ["Acceptance plan commit", "acceptance tester", "squash commit message"],
    "audit.md": ["Acceptance plan hash"],
    "roles/acceptance-tester.md": ["Acceptance plan hash"],
    "templates/task.md": ["Acceptance plan hash:"],
    "templates/pr-body.md": ["Acceptance plan hash", "<AC-ID>: <criterion in words>", "Squash commit message"],
    "templates/project-map.md": ["Targeted checks", "Typical duration"],
}
check_rules = {
    "templates/local-workflow.md": ["targeted checks", "must pass once on the exact commit", "outside the repository directory", "does not grant permission to commit", "in the completion report", "without the `Acceptance plan hash` line"],
    "workflow.md": ["targeted checks", "must pass once on the exact commit", "outside the repository directory", "does not grant permission to commit", "in the completion report", "without the `Acceptance plan hash` line"],
    "templates/skills/execute-task-workflow/SKILL.md": ["targeted checks", "does not grant permission to commit", "completion report"],
    "roles/implementer.md": ["targeted checks"],
    "roles/reviewer.md": ["outside the repository directory"],
}
chat_rules = {
    "templates/local-workflow.md": ["--before-code", "a follow-up in the same session", "only when the approval request said so", "open the pull request in one question", "in full in the chat", "propose its title", "check the hosting tool", "Full checks line", "pre-push hook", "state the route", "before the tests commit exists", "re-run the affected Plan steps", "Commits added after review", "counts as a fresh session", "checkpoint summary comes before"],
    "workflow.md": ["--before-code", "a follow-up in the same session", "only when the approval request said so", "open the pull request in one question", "in full in the chat", "propose its title", "check the hosting tool", "Full checks line", "pre-push hook", "state the route", "before the tests commit exists", "re-run the affected Plan steps", "Commits added after review", "counts as a fresh session", "checkpoint summary comes before"],
    "templates/skills/execute-task-workflow/SKILL.md": ["--before-code", "a follow-up in the same session", "only when the approval request said so", "open the pull request in one question", "in full in the chat", "state the route", "Full checks line", "architecture.md", "playbook clone once"],
    "templates/skills/review-task/SKILL.md": ["Full checks line", "commits added after review"],
    "roles/reviewer.md": ["Full checks line"],
    "roles/implementer.md": ["Full checks line", "before the tests commit exists"],
    "roles/acceptance-tester.md": ["re-run the affected Plan steps"],
    "templates/project-map.md": ["Full checks:", "Hooks that run checks:"],
    "bootstrap.md": ["Full checks", "hooks that run checks"],
}
merge_rules = {
    "templates/pr-body.md": ["merge_request.create", "gh pr create", "glab mr merge --squash", "gh pr merge --squash"],
    "templates/local-workflow.md": ["cannot see a squash merge", "repeat the squash commit message in full", "Phase reviews", "the hook does not run", "start a service, container", "finishes before review starts", "approval question goes in a later", "An unanswered question", "light variant", "not in the task folder"],
    "workflow.md": ["cannot see a squash merge", "repeat the squash commit message in full", "Phase reviews", "the hook does not run", "start a service, container", "finishes before review starts", "approval question goes in a later", "An unanswered question", "light variant", "not in the task folder", "apply to the final run"],
    "templates/skills/execute-task-workflow/SKILL.md": ["merge_request.create", "light variant", "finishes before review starts", "start a service, container"],
    "templates/skills/review-task/SKILL.md": ["Phase reviews"],
    "roles/reviewer.md": ["Phase reviews"],
    "templates/capability-map.md": ["apply to the final run"],
    "bootstrap.md": ["ignores the task artifacts path"],
    "audit.md": ["Lint scans task artifacts"],
}
v010_rules = {
    "templates/agents-entry.md": ["write the route and why in the chat before the first edit", "a route named only there was not stated", "a follow-up task in the same session", "load the `execute-task-workflow` skill before the checkpoint"],
    "templates/local-workflow.md": ["stop reading here", "the human cannot see your thinking", "Base: <branch>", "review-report.md", "roles/implementer.md", "Accepted without review:", "new `Reviewed commit: <sha>` line", "git stash push", "git add <paths>", "When the owner does not let agents commit", "Fix the cause of every FAIL"],
    "workflow.md": ["Base: <branch>", "Accepted without review:", "git stash push", "When the owner does not let agents commit", "scaffolding task"],
    "bootstrap.md": ["**Formatters.**", "prettier-ignore-start", "list the skill copies in `.prettierignore`", "Differences that only a formatter made", "replacing the block would delete it", "## Local additions"],
    "templates/task.md": ["Base:", "Accepted without review:"],
    "greenfield.md": ["before its review, run bootstrap in update mode"],
}
v07_rules = {
    "templates/task.md": ["Approved:", "Human-facing change:"],
    "roles/implementer.md": ["Approved:", "refuse"],
    "templates/skills/execute-task-workflow/SKILL.md": ["### What I did", "### Run next", "Reviewed at", "check-task.sh"],
    "workflow.md": ["Approved:", "Human-facing change", "check-task.sh", "git commit -- <paths>", "stop and wait"],
    "templates/local-workflow.md": ["### What I did", "### Run next", "Approved:", "check-task.sh", "git commit -- <paths>", "stop and wait", "## Languages", "Conversation language"],
    "bootstrap.md": ["Conversation language", ".cursor-plugin/plugin.json"],
    "README.md": ["~/.cursor/plugins/local/agent-playbook"],
}
# Keep rule files from growing and repeating themselves.
word_budgets = {"workflow.md": 5760, "templates/local-workflow.md": 4160, "bootstrap.md": 3175, "onboarding.md": 1240, "audit.md": 1280, "integrations.md": 1680, "greenfield.md": 800}
word_budgets.update({str(p.relative_to(root)): 1390 for p in root.glob("templates/skills/*/SKILL.md")})
word_budgets.update({str(p.relative_to(root)): 930 for p in root.glob("roles/*.md")})
for rule_file, budget in word_budgets.items():
    words = len((root / rule_file).read_text(encoding="utf-8").split())
    if words > budget:
        errors.append(f"{rule_file}: {words} words, over its budget of {budget}; shorten before adding rules")
    rule_text = re.sub(r"```.*?```", "", (root / rule_file).read_text(encoding="utf-8"), flags=re.DOTALL)
    seen = set()
    for sentence in re.split(r"(?<=[.!?])\s+|\n", rule_text):
        if len(sentence.split()) < 12:
            continue
        key = re.sub(r"\W+", " ", sentence.lower()).strip()
        if key in seen:
            errors.append(f"{rule_file}: sentence repeated in the same file: {sentence.strip()[:80]}")
        seen.add(key)
for skill_file in root.glob("templates/skills/*/SKILL.md"):
    if not re.fullmatch(r"[a-z0-9-]+", skill_file.parent.name):
        errors.append(f"{skill_file.relative_to(root)}: skill directory names use lowercase letters, digits, and hyphens")
for described in list(root.glob("templates/skills/*/SKILL.md")) + list(root.glob("plugin/commands/*.md")):
    match = re.search(r"^description:\s*(.+)$", described.read_text(encoding="utf-8"), re.MULTILINE)
    if not match or len(match.group(1)) > 1000:
        errors.append(f"{described.relative_to(root)}: description missing or over 1000 characters")
for rule_file in ["templates/local-workflow.md", "bootstrap.md"] + [str(p.relative_to(root)) for p in root.glob("templates/skills/*/SKILL.md")] + [str(p.relative_to(root)) for p in root.glob("roles/*.md")]:
    if "| Signal | Direct | Fast | Standard | Full |" in (root / rule_file).read_text(encoding="utf-8"):
        errors.append(f"{rule_file}: the route size table lives only in workflow.md")

for rule_file, phrases in v07_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing v0.7 rule: {phrase}")
for rule_file, phrases in v010_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing v0.10 rule: {phrase}")
for rule_file, phrases in merge_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing merge rule: {phrase}")
for rule_file, phrases in chat_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing chat rule: {phrase}")
for rule_file, phrases in check_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing check rule: {phrase}")
for rule_file, phrases in process_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing process rule: {phrase}")

import ast as _ast
_source = (root / "scripts/validate.sh").read_text(encoding="utf-8")
for _block in _source.split("<<'PY'\n")[1:]:
    for _node in _ast.walk(_ast.parse(_block.split("\nPY\n", 1)[0])):
        if isinstance(_node, _ast.Dict):
            _keys = [k.value for k in _node.keys if isinstance(k, _ast.Constant)]
            for _key in sorted({k for k in _keys if _keys.count(k) > 1}):
                errors.append(f"scripts/validate.sh: duplicate rule key {_key!r} hides earlier phrases")

integrity_rules = {
    "workflow.md": ["Tests commit", "check-tests-diff.sh", "--repo <target>", "weakened in place", "minimal stubs", "new tests-only commit", "New tests added after the tests commit are allowed", "git hook rejects the tests commit", "never bypass hooks without that decision"],
    "templates/local-workflow.md": ["Tests commit", "check-tests-diff.sh", "--repo <target>", "minimal stubs", "new tests-only commit", "heuristic", "git hook rejects the tests commit", "never skip or weaken tests, or bypass hooks, to get past it"],
    "audit.md": ["**Git hooks against tests-first:**", "Local additions"],
    "roles/reviewer.md": ["--repo <target>", "weakened in place", "check-tests-diff.sh"],
    "templates/skills/review-task/SKILL.md": ["--repo <target>", "check-tests-diff.sh"],
    "templates/task.md": ["Tests commit:"],
    "templates/review-report.md": ["## Test integrity"],
    "roles/implementer.md": ["Tests commit"],
}
for rule_file, phrases in integrity_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing integrity rule: {phrase}")

spec_rules = {
    "templates/specification.md": ["## Goals", "## User stories", "| ID | Story | Type | Given | When | Then |"],
    "workflow.md": ["No open questions, because", "n/a: <reason>", "Contracts and invariants", "two teams"],
    "templates/local-workflow.md": ["No open questions, because", "every user story"],
}
for rule_file, phrases in spec_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing spec rule: {phrase}")

size_rules = {
    "workflow.md": ["| Signal | Direct | Fast | Standard | Full |", "Risk always overrides size", "uncertain risk", "about 500 changed lines", "Task: <id>", "Any migration", "both are uncertain", "When review starts", "implementation session"],
    "templates/task.md": ["## Size check"],
    "templates/local-workflow.md": ["Risk always overrides size", "about 500 changed lines", "Task: <id>", "Any migration", "When review starts"],
}
for rule_file, phrases in size_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing size rule: {phrase}")

ship_rules = {
    "workflow.md": ["templates/pr-body.md", "keeps a changelog", "Security: static analysis", "clean checkout", "DAST", "staging"],
    "templates/project-map.md": ["Security: static analysis (SAST)", "Security: dependency audit", "Security: dynamic scan (DAST)", "Staging or preview"],
    "templates/local-workflow.md": ["clean checkout", "security", "pr-body", "means that path in the Playbook source at the Playbook revision", "playbook unavailable", "propose adding them"],
    "templates/pr-body.md": ["n/a — Direct/Fast"],
    "bootstrap.md": ["dependency audit"],
    "roles/reviewer.md": ["clean checkout"],
}
for rule_file, phrases in ship_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing ship rule: {phrase}")
pr_template = root / "templates/pr-body.md"
if pr_template.exists():
    for heading in ("## Acceptance criteria evidence", "## Test integrity", "## Security checks", "## Release note"):
        if heading not in pr_template.read_text(encoding="utf-8"):
            errors.append(f"templates/pr-body.md: missing {heading}")

artifact_rules = {
    "workflow.md": ["templates/ux-flow.md", "templates/architecture.md", "Mutation testing", "existing components", "before this checkpoint", "Critical domain logic means", "never install"],
    "templates/local-workflow.md": ["ux-flow", "architecture", "Mutation testing", "never install"],
    "templates/pr-body.md": ["Mutation testing"],
    "templates/project-map.md": ["Quality: mutation testing"],
    "templates/capability-map.md": ["Design system"],
    "bootstrap.md": ["design system", "mutation"],
}
for rule_file, phrases in artifact_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing artifact rule: {phrase}")

onboarding_rules = {
    "bootstrap.md": ["(onboarding.md)", "onboarding.md#update-mode"],
    "onboarding.md": ["one decision per question", "never changes another recorded model", "(Recommended)", "asked, not answered", "Silence is never acceptance", "Considered, not risk zones", "never re-asks", "explicit yes", "owner installs"],
    "workflow.md": ["starts at that zone's minimum route", "Keep each question to one decision", "structured question tool"],
    "templates/local-workflow.md": ["starts at that zone's minimum route", "| Independent review |"],
    "templates/capability-map.md": ["## Risk zones", "| Zone | Paths | Why | Minimum route | Source |", "Considered, not risk zones"],
    "templates/integration-map.md": ["## Tools (MCP servers and plugins)", "| Tool and version | Need | Scope | Config path | Status | Approved on |"],
    "integrations.md": ["## Recommending MCP servers and plugins", "environment-variable references", "read-only", "never production credentials"],
    "templates/local-workflow.md#roster": ["Onboarding may add the `Independent review` row and fill roster rows that are missing, `unknown — asked, not answered`, or `session default` when the owner asks, only from the owner's answers; it never changes another recorded model."],
    "templates/integration-map.md#status": ["exactly one of these values, with no suffix"],
    "templates/capability-map.md#unanswered": ["| unknown — asked, not answered (<YYYY-MM-DD>) | — | — | — | — |"],
    "examples/task-tracker/docs/agent/integrations.md": ["| declined |"],
    "examples/task-tracker/docs/agent/workflow.md": ["| deep | `session default` (owner, 2026-11-21) |"],
    "examples/greenfield-notes/docs/agent/workflow.md": ["| deep | `session default` (owner, 2026-11-21) |"],
    "docs/flow.html": ["onboarding.md", '["Onboard", ', '["Онбоардинг", ', '["Онбординг", '],
}
cursor_rules = {
    "bootstrap.md": [".cursor/rules", ".cursorrules", "Cursor reads"],
    "onboarding.md": [".cursor/mcp.json"],
    "integrations.md": [".cursor/mcp.json", "${env:NAME}"],
    "README.md": ["Name only the agents you use"],
    "docs/flow.html": ["Cursor"],
    "templates/skills/initialize-agent-workflow/SKILL.md": ["Cursor"],
}
if "(keep only" in (root / "README.md").read_text(encoding="utf-8"):
    errors.append("README.md: agent-list note must sit outside the quick-start prompt")
for rule_file, phrases in cursor_rules.items():
    rule_text = (root / rule_file).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing Cursor rule: {phrase}")

audit_rules = {
    "bootstrap.md": ["Template files carry filling instructions", "(audit.md)", "Before the first step below", "approved repository findings must be gone", "<!-- Generated by the Agent Playbook."],
    "onboarding.md": ["(audit.md)", "Setup audit"],
    "greenfield.md": ["(audit.md)"],
    "audit.md": ["agent-docs-ignored", "agent-tasks-ignored", "scripts/audit-ai-setup.sh", "--global", "user-level:", "never fixes user-level", "judgment:", "Setup audit"],
    "templates/integration-map.md": ["## AI setup audit", "User-level audit:", "| Kind | Location | Decision | Source |"],
    "README.md": ["You may read my user-level AI setup (names and descriptions only) for the audit."],
    "integrations.md": ["Detection markers", "(audit.md)"],
    "examples/task-tracker/ONBOARDING.md": ["Setup audit"],
    "examples/task-tracker/docs/agent/integrations.md": ["User-level audit: declined (owner, 2026-11-21)"],
    "docs/flow.html": ["audit.md", '["Audit AI setup", ', '["Аудит AI", ', '["Аудит AI-настроек", ', 'data-lang="ru"'],
}
for rule_file, phrases in audit_rules.items():
    rule_path = root / rule_file
    rule_text = rule_path.read_text(encoding="utf-8") if rule_path.exists() else ""
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing audit rule: {phrase}")
markers_match = re.search(r"MARKERS = \{([^}]*)\}", (root / "scripts/audit-ai-setup.sh").read_text(encoding="utf-8"))
integrations_text = (root / "integrations.md").read_text(encoding="utf-8")
for marker in re.findall(r'"([^"]+)":', markers_match.group(1) if markers_match else ""):
    if f"`{marker}`" not in integrations_text:
        errors.append(f"integrations.md: detection marker {marker} from scripts/audit-ai-setup.sh is not listed")

notest_rules = {
    "templates/agents-entry.md": ["Workflow precedence:"],
    "bootstrap.md": ["`none configured`"],
    "workflow.md": ["### Repositories without a test runner", "Acceptance plan commit", "propose adding a test runner"],
    "templates/local-workflow.md": ["Acceptance plan commit", "no test runner", "roles/acceptance-tester.md"],
    "templates/task.md": ["Acceptance plan commit"],
    "templates/pr-body.md": ["Acceptance plan results"],
    "workflow.md#acceptance": ["### 8a. Check acceptance in the running software", "never uses production"],
    "roles/acceptance-tester.md": ["Never use production", "real payments", "never install a tool", "do not read the implementation"],
    "roles/reviewer.md": ["acceptance plan was committed before implementation"],
    "onboarding.md": ["acceptance checks"],
    "templates/project-map.md": ["Agents may use it for acceptance checks"],
    "docs/flow.html": ["Acceptance check in the running app", "Перевірка приймання в запущеному застосунку", "Проверка приёмки в запущенном приложении"],
}
for rule_file, phrases in notest_rules.items():
    rule_text = (root / rule_file.split("#", 1)[0]).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file}: missing no-test-runner rule: {phrase}")

review_fix_rules = {
    "onboarding.md": ["Whenever a staging or preview environment exists", "never a password"],
    "workflow.md#plan": ["Whenever step 8a will apply", "`fail` is always blocking", "explicit owner acceptance", "report `no automated tests`", "create the acceptance plan commit at that point"],
    "templates/local-workflow.md#plan": ["whenever the acceptance tester will run"],
    "roles/acceptance-tester.md#safety": ["which backend", "real people", "the project's own dependencies", "integrations.md", "personal data"],
    "roles/reviewer.md#fail": ["`fail` is blocking", "When the repository has a test runner, verify", "latest acceptance plan commit"],
    "roles/implementer.md": ["Plan section"],
    "templates/skills/review-task/SKILL.md": ["acceptance.md"],
    "templates/agents-entry.md#precedence": ["unless the human asks otherwise in the session"],
    "templates/pr-body.md#na": ["n/a — no test runner"],
    "templates/review-report.md": ["n/a — no test runner"],
    "templates/task.md#list": ["in order"],
    "audit.md#gitignore": ["`docs/*` then `!docs/agent/`"],
    "templates/capability-map.md#visible": ["\nOnly include workstreams supported by evidence", "\nIf the owner names none, keep one row"],
}
for rule_file, phrases in review_fix_rules.items():
    rule_text = (root / rule_file.split("#", 1)[0]).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file.split('#', 1)[0]}: missing review-fix rule: {phrase}")

safety_rules = {
    "workflow.md#deploy": ["## Safety on every route", "general \"do it\"", "force-push", "auto-merge", "release/*"],
    "templates/local-workflow.md#deploy": ["## Safety on every route", "branch that deploys", "never ask for passwords"],
    "templates/project-map.md#deploy": ["Branches that deploy on push or merge", "Other deploy triggers", "Test account credentials"],
    "bootstrap.md#deploy": ["branches that deploy"],
    "templates/skills/execute-task-workflow/SKILL.md#deploy": ["Safety on every route", "general \"do it\""],
    "roles/acceptance-tester.md#secrets": ["Never ask for passwords"],
    "workflow.md#secrets": ["Never ask for passwords"],
}
for rule_file, phrases in safety_rules.items():
    rule_text = (root / rule_file.split("#", 1)[0]).read_text(encoding="utf-8")
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file.split('#', 1)[0]}: missing safety rule: {phrase}")

for rule_file, phrases in onboarding_rules.items():
    rule_path = root / rule_file.split("#", 1)[0]
    rule_text = rule_path.read_text(encoding="utf-8") if rule_path.exists() else ""
    for phrase in phrases:
        if phrase not in rule_text:
            errors.append(f"{rule_file.split('#', 1)[0]}: missing onboarding rule: {phrase}")

if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)

print("Validated required files, skills, and local Markdown link targets.")
PY

example_root="$repository_root/examples/task-tracker"
if ! example_output="$(cd "$example_root" && PYTHONPATH=src python3 -m unittest discover -s tests -t . 2>&1)"; then
  echo "$example_output" >&2
  echo "example tests failed (examples/task-tracker)" >&2
  exit 1
fi
echo "Example tests passed."

if [[ ! -f "$example_root/ONBOARDING.md" ]]; then
  echo "Missing example file: examples/task-tracker/ONBOARDING.md" >&2
  exit 1
fi
"$repository_root/scripts/check-target.sh" --no-skills --agents claude,codex "$example_root"

for example in task-tracker greenfield-notes; do
  if ! audit_output="$("$repository_root/scripts/audit-ai-setup.sh" "$repository_root/examples/$example")"; then
    echo "$audit_output" >&2
    echo "examples/$example: AI setup audit reports warnings" >&2
    exit 1
  fi
done

greenfield_root="$repository_root/examples/greenfield-notes"
if [[ ! -f "$greenfield_root/INTERVIEW.md" ]]; then
  echo "Missing example file: examples/greenfield-notes/INTERVIEW.md" >&2
  exit 1
fi
"$repository_root/scripts/check-target.sh" --no-skills --agents claude,codex "$greenfield_root"
python3 - "$greenfield_root" <<'PY'
import re
import sys
from pathlib import Path

errors = []
for name in ("project-map.md", "capability-map.md"):
    path = Path(sys.argv[1]) / "docs" / "agent" / name
    status_column = None
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.startswith("|"):
            status_column = None
            continue
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if "Status" in cells:
            status_column = cells.index("Status")
        elif status_column is not None and not set(cells[0]) <= set("-: "):
            value = re.sub(r"[`\s]", "", cells[status_column]).lower() if status_column < len(cells) else ""
            if value not in ("planned", "unknown"):
                errors.append(f"examples/greenfield-notes/docs/agent/{name}:{number}: status must be planned or unknown before scaffolding, got {cells[status_column]!r}")
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.startswith(("|", "#", "Status:", "Last verified", "Verified on")) and re.search(r"\bverified\b", line, re.IGNORECASE) and "planned" not in line:
            errors.append(f"examples/greenfield-notes/docs/agent/{name}:{number}: prose claims something is verified")
if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)
PY

# The suites are independent, so they run at the same time; each prints its own failures.
suite_pids=()
suite_names=(check-target audit-ai-setup check-tests-diff check-task sync-stop-rules evals)
for suite in "${suite_names[@]}"; do
  bash "$repository_root/tests/$suite/run.sh" &
  suite_pids+=("$!")
done
suites_failed=0
for index in "${!suite_pids[@]}"; do
  wait "${suite_pids[$index]}" || { echo "tests/${suite_names[$index]}/run.sh failed" >&2; suites_failed=1; }
done
[[ "$suites_failed" == 0 ]] || exit 1
python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$repository_root/evals/transcript.py"
python3 "$repository_root/scripts/sync-stop-rules.py" --check
for entry in plugin.json commands; do
  if [[ -e "$repository_root/$entry" ]]; then
    echo "A root $entry would be read by Codex or Cursor instead of, or next to, the plugin's own manifest; keep entry points in plugin/" >&2
    exit 1
  fi
done
if [[ -e "$repository_root/skills" ]]; then
  echo "A root skills/ directory would make the plugin ship the workflow skills next to each repository's own copies; keep skill templates in templates/skills/ and plugin entry skills in plugin/skills/" >&2
  exit 1
fi
bash -n "$repository_root/evals/run.sh"
for scenario in "$repository_root"/evals/scenarios/*/; do
  for required in prompt.txt rubric.md; do
    [[ -s "$scenario$required" ]] || { echo "Eval scenario $(basename "$scenario") is missing $required" >&2; exit 1; }
  done
  [[ ! -f "${scenario}setup.sh" ]] || bash -n "${scenario}setup.sh" || { echo "Eval scenario $(basename "$scenario"): setup.sh has a syntax error" >&2; exit 1; }
done

example_spec="$repository_root/examples/task-tracker/docs/agent/tasks/002-due-dates/specification.md"
if [[ ! -f "$example_spec" ]]; then
  echo "Missing example specification: examples/task-tracker/docs/agent/tasks/002-due-dates/specification.md" >&2
  exit 1
fi
if grep -n '`<' "$example_spec"; then
  echo "Unfilled placeholder in the example specification" >&2
  exit 1
fi
for required in '| happy |' '| error |' 'n/a:'; do
  if ! grep -qF -- "$required" "$example_spec"; then
    echo "Example specification is missing: $required" >&2
    exit 1
  fi
done

if [[ ! -f "$repository_root/examples/task-tracker/docs/agent/tasks/002-due-dates/ux-flow.md" ]]; then
  echo "Missing example UX flow: examples/task-tracker/docs/agent/tasks/002-due-dates/ux-flow.md" >&2
  exit 1
fi

# Plugin packaging: manifests parse, names and versions agree with each other and with the README update prompt.
python3 - "$repository_root" <<'PY'
import json
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
errors = []
manifests = {}
for name in (".claude-plugin/marketplace.json", ".claude-plugin/plugin.json", ".codex-plugin/plugin.json", ".cursor-plugin/plugin.json", ".agents/plugins/marketplace.json"):
    try:
        manifests[name] = json.loads((root / name).read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        errors.append(f"{name}: unreadable plugin manifest ({error})")
if not errors:
    for name in (".claude-plugin/plugin.json", ".codex-plugin/plugin.json", ".cursor-plugin/plugin.json"):
        if manifests[name].get("name") != "agent-playbook":
            errors.append(f"{name}: plugin name must be agent-playbook")
    for name in (".claude-plugin/marketplace.json", ".agents/plugins/marketplace.json"):
        entries = [p for p in manifests[name].get("plugins", []) if p.get("name") == "agent-playbook"]
        if manifests[name].get("name") != "agent-playbook" or len(entries) != 1:
            errors.append(f"{name}: marketplace must be named agent-playbook and list the agent-playbook plugin once")
    versions = {manifests[name].get("version") for name in (".claude-plugin/plugin.json", ".codex-plugin/plugin.json", ".cursor-plugin/plugin.json")}
    readme = re.search(r"agent-playbook v(\d+\.\d+\.\d+)\. Read", (root / "README.md").read_text(encoding="utf-8"))
    if len(versions) != 1 or None in versions:
        errors.append(f"plugin manifests disagree on version: {sorted(map(str, versions))}")
    elif not readme or readme.group(1) not in versions:
        errors.append("README update prompt version must equal the plugin manifest version")
    else:
        for example in ("task-tracker", "greenfield-notes"):
            if f"Playbook revision: `v{readme.group(1)}`" not in (root / "examples" / example / "docs/agent/workflow.md").read_text(encoding="utf-8"):
                errors.append(f"examples/{example}: Playbook revision must be the release v{readme.group(1)}")
    # A list of files or an object also passes `claude plugin validate`, but installs no commands.
    if manifests[".claude-plugin/plugin.json"].get("commands") != "./plugin/commands/":
        errors.append('.claude-plugin/plugin.json: "commands" must be the directory "./plugin/commands/"')
    for name in (".codex-plugin/plugin.json", ".cursor-plugin/plugin.json"):
        if manifests[name].get("skills") != "./plugin/skills/":
            errors.append(f'{name}: "skills" must be "./plugin/skills/"')
for command in ("start", "update"):
    text = (root / "plugin" / "commands" / f"{command}.md").read_text(encoding="utf-8")
    for phrase in ("disable-model-invocation: true", "${CLAUDE_PLUGIN_ROOT}/bootstrap.md"):
        if phrase not in text:
            errors.append(f"plugin/commands/{command}.md: missing {phrase}")
if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)
PY

if command -v claude >/dev/null 2>&1; then
  if ! plugin_output="$(claude plugin validate "$repository_root" 2>&1)"; then
    echo "$plugin_output" >&2
    echo "claude plugin validate failed" >&2
    exit 1
  fi
fi
