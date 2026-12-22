#!/usr/bin/env bash
# Check an initialized target repository against the playbook templates. Never writes.
# Lines starting with "note:" are advice; they do not fail the check.
#
# Usage: scripts/check-target.sh [--agents claude,codex,cursor] [--no-skills] <target-dir>
#   --agents     agents the target was initialized for (claude, codex, cursor). Default: Codex
#                always; Claude Code when the target root has CLAUDE.md or .claude/; Cursor when
#                it has .cursor/ or .cursorrules. Cursor reads AGENTS.md and .agents/skills/,
#                so it adds no requirements beyond Codex.
#   --no-skills  skip the workflow-skill checks (for fixtures that omit skill copies).
set -euo pipefail

agents=""
skills=1
while [[ $# -gt 1 ]]; do
  case "$1" in
    --agents) agents="$2"; shift 2 ;;
    --no-skills) skills=0; shift ;;
    *) break ;;
  esac
done
if [[ $# -ne 1 || ! -d "$1" ]]; then
  echo "usage: $0 [--agents claude,codex,cursor] [--no-skills] <target-dir>" >&2
  exit 2
fi

playbook_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target_root="$(cd "$1" && pwd)"

python3 -X utf8 -I - "$playbook_root" "$target_root" "$agents" "$skills" <<'PY'
import difflib
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

playbook, target = Path(sys.argv[1]), Path(sys.argv[2])
agents_arg, check_skills = sys.argv[3], sys.argv[4] == "1"
errors = []
START, END = "<!-- agent-playbook:start -->", "<!-- agent-playbook:end -->"
PLACEHOLDER = re.compile(r"`<[^`>]+>`")
SKIPPED_DIRS = {".git", "node_modules", "vendor", "third_party", ".venv", "venv", "dist", "build", "__pycache__", ".tox"}
SKILL_NAMES = sorted(p.parent.name for p in (playbook / "templates" / "skills").glob("*/SKILL.md"))

STOP_RULES = (playbook / "templates" / "stop-rules.md").read_text(encoding="utf-8").strip()
STOP_START, STOP_END = "<!-- agent-playbook:stop-rules:start -->", "<!-- agent-playbook:stop-rules:end -->"

KNOWN_AGENTS = {"claude", "codex", "cursor"}
if agents_arg:
    agents = {a.strip() for a in agents_arg.split(",") if a.strip()}
    unknown = sorted(agents - KNOWN_AGENTS)
    if unknown:
        print(f"unknown agent(s): {', '.join(unknown)}; known: {', '.join(sorted(KNOWN_AGENTS))}", file=sys.stderr)
        raise SystemExit(2)
else:
    agents = {"codex"} | ({"claude"} if (target / "CLAUDE.md").exists() or (target / ".claude").exists() else set())
    if (target / ".cursor").exists() or (target / ".cursorrules").exists():
        agents.add("cursor")


def rel(path):
    return path.relative_to(target).as_posix()


def read(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError as error:
        errors.append(f"{rel(path)}: cannot be read ({type(error).__name__})")
        return ""


def find(name):
    for directory, subdirs, files in os.walk(target):
        # Claude Code keeps whole checkouts of the repository in .claude/worktrees/.
        subdirs[:] = [d for d in subdirs if d not in SKIPPED_DIRS and not (d == "worktrees" and Path(directory).name == ".claude")]
        if name in files:
            yield Path(directory) / name


def managed_lines(text):
    if text.count(START) != 1 or text.count(END) != 1 or text.index(START) > text.index(END):
        return None
    return text.split(START, 1)[1].split(END, 1)[0].strip("\n").splitlines()


def line_pattern(template_line):
    parts = PLACEHOLDER.split(template_line)
    return re.compile("^" + "`[^`]+`".join(re.escape(part) for part in parts) + "$")


def check_block(path, template_name):
    template = managed_lines(read(playbook / "templates" / template_name))
    actual = managed_lines(read(path))
    if actual is None:
        errors.append(f"{rel(path)}: needs exactly one agent-playbook start and end marker")
        return
    if len(actual) != len(template):
        errors.append(f"{rel(path)}: managed block has {len(actual)} lines, template {template_name} has {len(template)}")
        matcher = difflib.SequenceMatcher(None, [PLACEHOLDER.sub("", line) for line in template], actual, autojunk=False)
        extra = [line for tag, _, _, start, end in matcher.get_opcodes() if tag in ("insert", "replace") for line in actual[start:end]]
        for line in [e for e in extra if e.strip() and not any(line_pattern(want).match(e) for want in template)][:5]:
            errors.append(f"{rel(path)}: not in the template: {line!r}; an update replaces the managed block, so move the repository's own rules outside it (Local additions in workflow.md)")
        return
    for number, (want, got) in enumerate(zip(template, actual), 1):
        if not line_pattern(want).match(got):
            errors.append(f"{rel(path)}: managed line {number} differs from {template_name}: {got!r}")


def check_claude(claude, agents_file):
    if claude.is_symlink():
        if claude.resolve() != agents_file.resolve():
            errors.append(f"{rel(claude)}: symlink does not point to its sibling AGENTS.md")
    elif not claude.exists():
        errors.append(f"{rel(claude)}: missing sibling of {rel(agents_file)}")
    else:
        check_block(claude, "claude-entry.md")
        imports, in_fence = 0, False
        for line in read(claude).splitlines():
            if line.lstrip().startswith(("```", "~~~")):
                in_fence = not in_fence
            elif not in_fence and line.strip() == "@AGENTS.md":
                imports += 1
        if imports != 1:
            errors.append(f"{rel(claude)}: must import @AGENTS.md exactly once outside code fences, found {imports}")


# Entry points. The root AGENTS.md is always managed and must match the template exactly.
# Nested AGENTS.md files are managed only when they carry markers; they inherit root policy,
# so they are checked for placeholders and their CLAUDE.md sibling, not compared with the template.
root_agents = target / "AGENTS.md"
if not root_agents.exists():
    errors.append("AGENTS.md: missing")
else:
    check_block(root_agents, "agents-entry.md")
managed_agents = [root_agents] if root_agents.exists() else []
managed_agents += [p for p in find("AGENTS.md") if p != root_agents and START in read(p)]
if "claude" in agents:
    for agents_file in managed_agents:
        check_claude(agents_file.with_name("CLAUDE.md"), agents_file)

# Local workflow documents.
docs = target / "docs" / "agent"
for name in ("workflow.md", "project-map.md", "capability-map.md"):
    if not (docs / name).exists():
        errors.append(f"docs/agent/{name}: missing")
if (docs / "workflow.md").exists():
    check_block(docs / "workflow.md", "local-workflow.md")
TOOL_STATUSES = {"configured", "approved, owner installs", "declined"}


def table_cells(line):
    """Split a Markdown table row on pipes outside code spans."""
    cells, current, in_code, escaped = [], "", False, False
    for char in line.strip().strip("|"):
        if escaped:
            current += char
            escaped = False
            continue
        if char == "\\":
            escaped = True
            continue
        if char == "`":
            in_code = not in_code
        if char == "|" and not in_code:
            cells.append(current.strip())
            current = ""
        else:
            current += char
    cells.append(current.strip())
    return cells


capability_map = docs / "capability-map.md"
if capability_map.exists() and not any(line.strip() == "## Risk zones" for line in read(capability_map).splitlines()):
    errors.append("docs/agent/capability-map.md: missing ## Risk zones section")
integration_map = docs / "integrations.md"
if integration_map.exists():
    in_tools, header, status_column, row = False, None, None, 0
    for line in read(integration_map).splitlines():
        if line.startswith("## "):
            in_tools = line.strip() == "## Tools (MCP servers and plugins)"
            header = None
            continue
        if not in_tools or not line.lstrip().startswith("|"):
            continue
        cells = table_cells(line)
        if header is None:
            header = cells
            status_column = cells.index("Status") if "Status" in cells else None
            if status_column is None:
                errors.append("docs/agent/integrations.md: tools table has no Status column")
        elif status_column is None:
            continue
        elif not set("".join(cells)) <= set("-: "):
            row += 1
            value = cells[status_column].replace("`", "").strip() if status_column < len(cells) else ""
            if value not in TOOL_STATUSES:
                errors.append(f"docs/agent/integrations.md: tools row {row} has status {value!r}")

# Placeholders and links in generated files.
entry_files = []
for agents_file in managed_agents:
    entry_files += [agents_file, agents_file.with_name("CLAUDE.md")]
generated = [p for p in [*entry_files, *sorted(docs.glob("*.md"))] if p.exists() and not p.is_symlink()]
FENCE_OPEN = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
ATX = re.compile(r"^ {0,3}#{1,6}(?:\s+(.*?))?(?:\s+#+)?\s*$")
SETEXT = re.compile(r"^ {0,3}(=+|-+)\s*$")
QUOTE = re.compile(r"^ {0,3}(?:>\s?)+")


def without_fences(text):
    """Blank out fenced code blocks (CommonMark rules: indent <= 3, closing run >= opening run)."""
    out, fence = [], None
    for line in text.splitlines():
        if fence:
            closing = re.match(r"^ {0,3}(" + re.escape(fence[0]) + "{" + str(len(fence)) + r",})\s*$", line)
            out.append("")
            if closing:
                fence = None
            continue
        opening = FENCE_OPEN.match(line)
        if opening and not (opening.group(1)[0] == "`" and "`" in opening.group(2)):
            fence = opening.group(1)
            out.append("")
            continue
        out.append(line)
    return out


def prose(text):
    return re.sub(r"(`+)(?:(?!\1).)+?\1", "", "\n".join(without_fences(text)))


def slug_text(heading):
    text = re.sub(r"!?\[([^]]*)\]\([^)]*\)", r"\1", heading)
    text = re.sub(r"<[^>]+>", "", text).replace("`", "").replace("*", "")
    text = re.sub(r"(?<!\w)_+|_+(?!\w)", "", text)
    return re.sub(r"[^\w\- ]", "", text.strip().lower()).replace(" ", "-")


def anchors(path):
    headings, paragraph = [], []
    for line in without_fences(read(path)):
        line = QUOTE.sub("", line)
        atx = ATX.match(line)
        if atx:
            headings.append(atx.group(1) or "")
            paragraph = []
        elif SETEXT.match(line) and paragraph:
            headings.append(" ".join(paragraph))
            paragraph = []
        elif line.strip():
            paragraph.append(line.strip())
        else:
            paragraph = []
    slugs = {name.lower() for name in re.findall(r"<[a-zA-Z][^<>]*\s(?:id|name)=[\"']([^\"']+)[\"']", prose(read(path)))}
    occurrences = {}
    for heading in headings:
        base = slug = slug_text(heading)
        while slug in occurrences:
            occurrences[base] += 1
            slug = f"{base}-{occurrences[base]}"
        occurrences[slug] = 0
        slugs.add(slug)
    return slugs


def links(text):
    """Yield link destinations, skipping images; handles nested brackets and balanced parentheses."""
    position = 0
    while True:
        close = text.find("](", position)
        if close < 0:
            return
        position = close + 2
        depth, start = 0, close
        while start >= 0:
            if text[start] == "]":
                depth += 1
            elif text[start] == "[":
                depth -= 1
                if depth == 0:
                    break
            start -= 1
        if start < 0 or (start > 0 and text[start - 1] == "!"):
            continue
        rest = text[position:].lstrip(" ")
        if rest.startswith("<"):
            end = rest.find(">")
            if end > 0:
                yield rest[1:end]
            continue
        destination, balance = "", 0
        for char in rest:
            if char.isspace() or (char == ")" and balance == 0):
                break
            balance += {"(": 1, ")": -1}.get(char, 0)
            destination += char
        if destination:
            yield destination


TEMPLATE_PLACEHOLDERS = {m for p in (playbook / "templates").glob("*.md") for m in PLACEHOLDER.findall(p.read_text(encoding="utf-8"))}


def unfilled(path, text):
    """Placeholders left from the templates; the repository may use angle brackets of its own outside the managed block."""
    managed = "\n".join(managed_lines(text) or [])
    own = "\n".join(without_fences(text.split(START, 1)[0] + "\n" + text.split(END, 1)[-1]) if managed else without_fences(text))
    entry = path.name in ("AGENTS.md", "CLAUDE.md")
    yield from PLACEHOLDER.findall(managed)
    for match in PLACEHOLDER.findall(own):
        name = match[2:-2]
        if re.fullmatch(r"[A-Z][A-Z0-9_-]*", name) or (match in TEMPLATE_PLACEHOLDERS and not (entry and re.fullmatch(r"[a-z]+", name))):
            yield match


for path in generated:
    text = read(path)
    if "<!-- template:" in text:
        errors.append(f"{rel(path)}: template guidance comment left in a generated file; remove it")
    for match in unfilled(path, text):
        errors.append(f"{rel(path)}: unfilled placeholder {match}")
    for raw in links(prose(text)):
        href = unquote(raw)
        if re.match(r"^[a-z][a-z0-9+.-]*:", href, re.IGNORECASE):
            continue
        local, _, anchor = href.partition("#")
        local = local.split("?", 1)[0]
        if local.startswith("/"):
            destination = target / local.lstrip("/")
        elif local:
            destination = path.parent / local
        else:
            destination = path
        if not destination.exists():
            errors.append(f"{rel(path)}: missing link target {href}")
        elif anchor and destination.is_file() and destination.suffix == ".md" and not re.fullmatch(r"L\d+(C\d+)?(-L?\d+(C\d+)?)?", anchor) and anchor.lower() not in anchors(destination):
            shown = rel(destination) if destination.resolve().is_relative_to(target) else destination
            errors.append(f"{rel(path)}: missing anchor #{anchor} in {shown}")

# Workflow skills.
if check_skills:
    locations = [".agents/skills"] + ([".claude/skills"] if "claude" in agents else [])
    for name in SKILL_NAMES:
        for location in locations:
            if not (target / location / name / "SKILL.md").exists():
                errors.append(f"{location}/{name}/SKILL.md: missing")
    # Every workflow skill must come from the playbook that workflow.md records.
    workflow_text = read(docs / "workflow.md") if (docs / "workflow.md").exists() else ""
    recorded = [re.search(rf"^Playbook {field}: `([^`]+)`", workflow_text, re.MULTILINE) for field in ("source", "revision")]
    for name in SKILL_NAMES:
        skill = target / ".agents" / "skills" / name / "SKILL.md"
        if not skill.exists():
            continue
        content = read(skill)
        if content.count(STOP_START) != 1 or content.count(STOP_END) != 1 or STOP_RULES not in content:
            errors.append(f"{rel(skill)}: stop rules block is missing, repeated, or differs from the playbook's templates/stop-rules.md")
        shipped = (playbook / "templates" / "skills" / name / "SKILL.md").read_text(encoding="utf-8").splitlines()
        body = [line.rstrip() for line in content.split("\n## Local additions", 1)[0].splitlines() if not line.startswith("<!-- Generated by the Agent Playbook.")]
        foreign = [line for line in body if line.strip() and line not in shipped]
        if foreign:
            errors.append(f"{rel(skill)}: not in the playbook's skill: {foreign[0][:120]!r}; an update replaces the skill, so keep the repository's own rules under a last '## Local additions' heading")
        elif [line for line in shipped if line.strip()] != [line for line in body if line.strip()]:
            errors.append(f"{rel(skill)}: lines of the playbook's skill are missing or moved")
        if not all(recorded):
            continue
        header = re.search(r"^<!-- Generated by the Agent Playbook\. Source: (.+)\. Revision: (\S+)\. -->$", content, re.MULTILINE)
        if not header:
            errors.append(f"{rel(skill)}: missing generated header")
        elif list(header.groups()) != [match.group(1) for match in recorded]:
            errors.append(f"{rel(skill)}: header source or revision differs from docs/agent/workflow.md")
for copy in sorted((target / ".claude" / "skills").glob("*/SKILL.md")):
    canonical = target / ".agents" / "skills" / copy.parent.name / "SKILL.md"
    if not canonical.exists() and copy.parent.name not in SKILL_NAMES:
        continue  # the repository's own Claude Code skill
    if not canonical.exists():
        errors.append(f"{rel(copy)}: no canonical copy in .agents/skills/")
    elif canonical.read_bytes() != copy.read_bytes():
        errors.append(f"{rel(copy)}: differs from {rel(canonical)}")


def uses_prettier():
    if any(target.glob(".prettierrc*")) or any(target.glob("prettier.config.*")):
        return True
    try:
        package = json.loads((target / "package.json").read_text(encoding="utf-8"))
        return "prettier" in package or any("prettier" in (package.get(key) or {}) for key in ("dependencies", "devDependencies"))
    except (OSError, ValueError, AttributeError, TypeError):
        return False


def prettier_skips(path):
    """Whether Prettier leaves the playbook's text in this file alone."""
    if path.resolve() != target.resolve() / rel(path):
        return True  # Prettier does not follow symbolic links
    before, start, rest = read(path).partition(START)
    after = rest.partition(END)[2]
    if start and before.rfind("<!-- prettier-ignore-start -->") > before.rfind("<!-- prettier-ignore-end -->") and "<!-- prettier-ignore-end -->" in after:
        return True
    ignore = target / ".prettierignore"
    if not ignore.is_file():
        return False
    if rel(path) in read(ignore).splitlines():
        return True
    # .prettierignore has the syntax of .gitignore, so git can answer for patterns.
    command = ["git", "-C", str(target), "-c", "core.fsmonitor=false", "-c", f"core.excludesFile={ignore}", "check-ignore", "-q", "--no-index", rel(path)]
    try:
        return subprocess.run(command, capture_output=True).returncode == 0
    except OSError:
        return False


if uses_prettier():
    # CLAUDE.md is left out: its block is one import line, which Prettier only surrounds with blank lines.
    ours = [*managed_agents, docs / "workflow.md"]
    if check_skills:
        ours += [target / location / name / "SKILL.md" for location in locations for name in SKILL_NAMES]
    for path in ours:
        if path.is_file() and not prettier_skips(path):
            how = "list it in .prettierignore" if path.name == "SKILL.md" else "put <!-- prettier-ignore-start --> and <!-- prettier-ignore-end --> around the managed block"
            print(f"note: {rel(path)}: Prettier may rewrite the playbook's text, and this check would then fail; {how}")
errors = list(dict.fromkeys(errors))

if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)
print(f"Target check passed: {target} (agents: {', '.join(sorted(agents))}; skills: {'checked' if check_skills else 'skipped'})")
PY
