#!/usr/bin/env bash
# Audit existing AI setup (instructions, skills, MCP servers, hooks, methodology tools) in a target
# repository. Read-only: never writes, executes, or installs anything.
#
# Usage: scripts/audit-ai-setup.sh [--global] <target-dir>
#   --global  also read user-level setup (names and descriptions only). Use only with the owner's permission.
# Output: one finding per line, "<level>\t<kind>\t<location>\t<detail>", level warning or info.
# Exit: 0 no warnings, 1 at least one warning, 2 usage error.
set -euo pipefail

global=0
while [[ $# -gt 1 ]]; do
  case "$1" in
    --global) global=1; shift ;;
    *) break ;;
  esac
done
if [[ $# -ne 1 || ! -d "$1" ]]; then
  echo "usage: $0 [--global] <target-dir>" >&2
  exit 2
fi

target_root="$(cd "$1" && pwd)"

python3 -X utf8 -I - "$target_root" "$global" <<'PY'
import json
import os
import re
import shlex
import sys
from pathlib import Path
from urllib.parse import unquote

try:
    import tomllib
except ImportError:  # Python before 3.11
    tomllib = None

target, use_global = Path(sys.argv[1]), sys.argv[2] == "1"
findings = set()
SKIPPED_DIRS = {".git", "node_modules", "vendor", "third_party", ".venv", "venv", "dist", "build", "__pycache__", ".tox"}
SKILL_ROOTS = {".agents", ".claude", ".cursor", ".codex"}
INSTRUCTION_NAMES = {"AGENTS.md", "CLAUDE.md", "GEMINI.md", ".cursorrules", ".windsurfrules", ".clinerules"}
MARKERS = {".specify/": "Spec Kit", "openspec/": "OpenSpec", ".planning/": "GSD", "docs/superpowers/": "Superpowers"}
LINK = re.compile(r"(?<!!)\[[^\]]*\]\((<[^>]+>|[^)\s]+)[^)]*\)")
ERRORS = (OSError, ValueError, TypeError, AttributeError, UnicodeError, RecursionError)


def clean(text):
    text = str(text).encode("utf-8", "replace").decode("utf-8")  # a lone surrogate cannot be printed
    return re.sub(r"[\t\r\n\x00-\x1f]+", " ", text).strip()


def add(level, kind, location, detail=""):
    findings.add((level, kind, clean(location), clean(detail)))


def unreadable(label, error, level="info"):
    add(level, "unreadable", label, type(error).__name__)


def as_dict(value):
    return value if isinstance(value, dict) else {}


def as_list(value):
    return value if isinstance(value, list) else []


def rel(path):
    return path.relative_to(target).as_posix()


def read(path, label):
    try:
        return path.read_text(encoding="utf-8-sig", errors="replace")
    except ERRORS as error:
        unreadable(label, error)
        return None


JSONC_STRING = re.compile(r'"(?:[^"\\]|\\.)*"?', re.S)
JSONC_GAP = re.compile(r"(?:\s|//[^\n]*|/\*.*?\*/)*", re.S)


def strip_jsonc(text):
    """Drop // and /* */ comments and trailing commas outside strings (Cursor accepts JSON with comments)."""
    out, i, n = [], 0, len(text)
    while i < n:
        char = text[i]
        if char == '"':
            end = JSONC_STRING.match(text, i).end()
            out.append(text[i:end]); i = end
        elif text.startswith("//", i):
            end = text.find("\n", i); i = n if end < 0 else end
        elif text.startswith("/*", i):
            end = text.find("*/", i + 2); i = n if end < 0 else end + 2
        elif char == ",":
            if not text.startswith(("}", "]"), JSONC_GAP.match(text, i + 1).end()):
                out.append(char)
            i += 1
        else:
            out.append(char); i += 1
    return "".join(out)


def load_json(path, label, jsonc=False, level="info"):
    text = read(path, label)
    if text is None:
        return None
    try:
        return json.loads(strip_jsonc(text) if jsonc else text)
    except ERRORS as error:
        unreadable(label, error, level)
        return None


def walk(root):
    for directory, subdirs, files in os.walk(root):
        # Claude Code keeps whole checkouts of the repository in .claude/worktrees/.
        subdirs[:] = sorted(d for d in subdirs if d not in SKIPPED_DIRS and not (d == "worktrees" and Path(directory).name == ".claude"))
        yield Path(directory), subdirs, files


def outside_fences(text):
    lines, fence = [], None
    for line in text.splitlines():
        marker = re.match(r"^ {0,3}(`{3,}|~{3,})", line)
        if fence:
            if marker and marker.group(1)[0] == fence[0] and len(marker.group(1)) >= len(fence):
                fence = None
            continue
        if marker:
            fence = marker.group(1)
            continue
        lines.append(line)
    return lines


def frontmatter_split(content):
    match = re.match(rb"^---\r?\n(.*?)\r?\n---\r?\n?", content, re.S)
    return (match.group(1), content[match.end():]) if match else (b"", content)


def skill_name(content, folder):
    head, _ = frontmatter_split(content)
    name = re.search(rb"^name:[ \t]*['\"]?([^'\"\r\n]+?)['\"]?[ \t]*\r?$", head, re.M)
    return name.group(1).decode("utf-8", "replace") if name else folder


def is_playbook_skill(content):
    """The generated header from bootstrap.md step 4.1, or an older header naming agent-playbook."""
    return re.match(rb"\s*<!--[^\n]*(Generated by the Agent Playbook|agent-playbook)", frontmatter_split(content)[1]) is not None


# Skills: name -> list of (location label, content bytes, is user level).
skills = {}
repo_skill_files = []


def collect_skills(skills_dir, label, user=False):
    try:
        skill_files = sorted(skills_dir.glob("*/SKILL.md"))
    except ERRORS as error:
        unreadable(label(skills_dir / "x" / "SKILL.md"), error)
        return
    for skill_file in skill_files:
        try:
            content = skill_file.read_bytes()
        except ERRORS as error:
            unreadable(label(skill_file), error)
            continue
        skills.setdefault(skill_name(content, skill_file.parent.name), []).append((label(skill_file), content, user))
        if not user:
            repo_skill_files.append(skill_file)


for directory, _, _ in walk(target):
    if directory.name == "skills" and directory.parent.name in SKILL_ROOTS:
        collect_skills(directory, lambda p: rel(p.parent))

# Instruction files.
instruction_files = []
for directory, _, files in walk(target):
    for name in sorted(files):
        path = directory / name
        if name in INSTRUCTION_NAMES or (name.endswith(".mdc") and directory.name == "rules" and directory.parent.name == ".cursor"):
            instruction_files.append(path)
copilot = target / ".github" / "copilot-instructions.md"
if copilot.exists():
    instruction_files.append(copilot)
for path in instruction_files:
    add("info", "instruction-sources", rel(path))

texts = {}
for path in instruction_files + repo_skill_files:
    if path.is_symlink() and not path.exists():
        add("info", "unreadable", rel(path), "dangling symlink")
        continue
    if not path.is_symlink():
        text = read(path, rel(path))
        if text is not None:
            texts[path] = text

for claude in [p for p in instruction_files if p.name == "CLAUDE.md"]:
    agents = claude.with_name("AGENTS.md")
    if not agents.exists() or claude not in texts:
        continue
    # Same rule as check-target.sh: a fence line at any indent toggles; exactly one import outside fences.
    imports, in_fence = 0, False
    for line in texts[claude].splitlines():
        if line.lstrip().startswith(("```", "~~~")):
            in_fence = not in_fence
        elif not in_fence and line.strip() == "@AGENTS.md":
            imports += 1
    if imports == 0:
        add("warning", "claude-import-missing", rel(claude), "does not import its sibling AGENTS.md")
    elif imports > 1:
        add("warning", "claude-import-missing", rel(claude), f"imports AGENTS.md {imports} times; expected once")

# Broken relative links in instruction files and repository skills.
for path, text in sorted(texts.items()):
    for line in outside_fences(text):
        for href in LINK.findall(re.sub(r"(`+)(?:(?!\1).)+?\1", "", line)):
            href = unquote(href.strip("<>"))
            if re.match(r"^[a-z][a-z0-9+.-]*:", href, re.I) or href.startswith("#"):
                continue
            local = href.split("#", 1)[0].split("?", 1)[0]
            destination = target / local.lstrip("/") if local.startswith("/") else path.parent / local
            if not destination.exists():
                add("warning", "broken-reference", rel(path), local)

# MCP servers: name -> list of (location label, definition key).
servers = {}


def definition_key(server):
    return json.dumps([server.get("command") or server.get("url"), as_list(server.get("args"))], sort_keys=True, default=str)


# ---- Literal secrets. A finding names the setting, never any part of its value.
SECRET_WORD = re.compile(r"KEYS?|PASS|PWD|PAT|CREDENTIALS?|O?AUTH|AUTHORIZATION|BEARER|COOKIE|DSN|\w*(TOKENS?|APIKEYS?|SECRETS?|PASSWORDS?|PASSWD|PASSPHRASE)")
# A last word that says the setting describes a secret rather than holds one.
DESCRIBES = set("PATH FILE DIR URL URI ENDPOINT HOST NAME VAR ENV ENABLED DISABLED REQUIRED TYPE MODE METHOD SCHEME PROVIDER LIMIT TTL EXPIRY LENGTH COUNT SIZE".split())
WORDS_OF_CHOICE = {"", "true", "false", "none", "yes", "no", "on", "off", "oauth", "basic", "bearer", "required", "optional"}
SCHEME = re.compile(r"^\s*(Bearer|Basic|Token|ApiKey|Digest)\b", re.I)
SAFE_NAME = re.compile(r"-{0,2}[A-Za-z_][\w.-]{0,60}")
URL = re.compile(r"[a-z][a-z0-9+.-]*://[^\s\"'<>]+", re.I)
REF = "\0"  # stands for a reference to a variable or a command's output


def without_references(text):
    """Replace ${NAME}, ${env:NAME}, ${input:id}, $NAME, $(command) with REF; a default such as ${NAME:-value} is literal."""
    def braces(match):
        default = re.match(r"(?:env:)?[A-Za-z_]\w*:?-(.*)$", match.group(1), re.S)
        return default.group(1) or REF if default else REF
    text = re.sub(r"\$\{([^{}]*)\}", braces, text)
    text = re.sub(r"\$\([^()]*\)|`[^`]*`", REF, text)
    return re.sub(r"\$[A-Za-z_]\w*", REF, text)


def is_secret_name(name):
    words = [w for w in re.split(r"[^A-Z0-9]+", re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name).upper()) if w]
    if not words or words == ["PWD"] or words[-1] in DESCRIBES:
        return False
    return any(SECRET_WORD.fullmatch(word) for word in words)


def is_literal(name, value):
    """Whether anything but references is left in the value; expects references already replaced."""
    if value.strip().lower() in WORDS_OF_CHOICE or (re.search(r"tokens$", name, re.I) and value.strip().isdigit()):
        return False
    if re.search(r"dsn$", name, re.I) and "://" in value:
        user = re.search(r"://([^/@\s]*)@", value)
        return bool(user and re.search(r"\w", user.group(1)))
    rest = re.sub(rf"[\w.-]+=(?={REF})", "", SCHEME.sub("", value))  # "session=${SESSION}"
    return bool(re.search(r"\w", rest))


def url_secrets(text):
    for url in URL.findall(text):
        user = re.match(r"[^:]+://[^/?#:@\s]*:([^/\s]*)@", url)
        if user and re.search(r"\w", user.group(1)):
            yield "url password"
        for name, value in re.findall(r"[?&;]([\w.-]+)=([^&#\s]*)", url):
            if is_secret_name(name) and is_literal(name, value):
                yield name


def token_secrets(tokens, depth=0):
    """Names of secrets among command-line words: --flag value, --flag=value, NAME=value, Header: value, user:password."""
    for index, token in enumerate(tokens):
        following = tokens[index + 1] if index + 1 < len(tokens) else ""
        yield from url_secrets(token)
        header = re.match(r"([A-Za-z][\w-]*):\s*(?!//)(\S.*)$", token, re.S)
        name, separator, value = token.partition("=")
        if header and is_secret_name(header.group(1)):
            if is_literal(header.group(1), header.group(2)):
                yield header.group(1)
        elif separator and SAFE_NAME.fullmatch(name):
            if is_secret_name(name) and is_literal(name, value):
                yield name.lstrip("-")
            elif depth < 3:
                yield from token_secrets([value], depth + 1)
        elif re.search(r"\s", token) and depth < 3:
            yield from token_secrets(shell_words(token), depth + 1)
        elif token in ("-u", "--user", "--proxy-user"):
            password = re.match(r"[^:\s]*:(.+)$", following)
            if password and re.search(r"\w", password.group(1)) and not password.group(1).isdigit():
                yield "user password"
        elif re.fullmatch(r"--?[A-Za-z][\w.-]*", token) and is_secret_name(token) and following and not following.startswith("-") and is_literal(token, following):
            yield token.lstrip("-")


def shell_words(text):
    try:
        lexer = shlex.shlex(text, posix=True, punctuation_chars=";|&()")
        lexer.whitespace_split = True
        lexer.commenters = ""
        return list(lexer)
    except ValueError:
        return text.split()


def setting_secrets(settings):
    """Names of secrets in env, headers, auth, and other settings, at any depth."""
    for key, value in settings.items():
        if key == "env_http_headers":  # maps a header to the name of a variable
            continue
        if isinstance(value, dict):
            yield from setting_secrets(value)
        elif isinstance(value, str):
            value = without_references(value)
            yield from url_secrets(value)
            if is_secret_name(str(key)) and is_literal(str(key), value):
                yield str(key)


def server_secrets(server):
    command = server.get("command")
    words = shell_words(without_references(command)) if isinstance(command, str) else []
    args = [without_references(a) for a in as_list(command) + as_list(server.get("args")) if isinstance(a, str)]
    for name in token_secrets(words + args):
        yield f"{name} (argument or URL)"
    yield from setting_secrets({k: v for k, v in server.items() if k != "command"})


def report_secrets(location, label, names):
    for name in set(names):
        bare = name.replace(" (argument or URL)", "")
        shown = name if SAFE_NAME.fullmatch(bare) or bare in ("url password", "user password") else "a setting"
        add("warning", "mcp-literal-secret", location, f"{label}: {shown} holds a literal value")


def add_server(name, server, label):
    report_secrets(f"mcp:{name}", label, server_secrets(server))
    servers.setdefault(str(name), []).append((label, definition_key(server)))


def add_servers(table, label):
    for name, server in sorted(as_dict(table).items()):
        if isinstance(server, dict):
            add_server(name, server, label)


def read_json_mcp(path, label, jsonc=False, key="mcpServers"):
    add_servers(as_dict(load_json(path, label, jsonc, level="warning")).get(key), label)


def read_vscode_mcp(path, label):
    read_json_mcp(path, label, jsonc=True, key="servers")


def read_jsonc_mcp(path, label):
    read_json_mcp(path, label, jsonc=True)


def toml_value(text):
    """Parse one TOML value (string, literal string, array, inline table, scalar); return (value, rest)."""
    text = text.lstrip()
    if text.startswith('"""'):
        match = re.match(r'"""((?:[^\\]|\\.)*?)"""', text, re.S)
        if not match:
            raise ValueError("unterminated multi-line string")
        return match.group(1), text[match.end():]
    if text.startswith("'''"):
        end = text.find("'''", 3)
        if end < 0:
            raise ValueError("unterminated multi-line string")
        return text[3:end], text[end + 3:]
    if text.startswith('"'):
        match = re.match(r'"((?:[^"\\]|\\.)*)"', text)
        if not match:
            raise ValueError("unterminated string")
        value = re.sub(r"\\U([0-9a-fA-F]{8})", lambda m: json.dumps(chr(int(m.group(1), 16)))[1:-1], match.group(0))
        return json.loads(value), text[match.end():]
    if text.startswith("'"):
        end = text.find("'", 1)
        if end < 0:
            raise ValueError("unterminated literal string")
        return text[1:end], text[end + 1:]
    if text.startswith("["):
        items, rest = [], text[1:]
        while True:
            rest = re.sub(r"^(\s|,|#[^\n]*)*", "", rest)
            if rest.startswith("]"):
                return items, rest[1:]
            if not rest:
                raise ValueError("unterminated array")
            item, rest = toml_value(rest)
            items.append(item)
    if text.startswith("{"):
        table, rest = {}, text[1:]
        while True:
            rest = rest.lstrip(" \t,")
            if rest.startswith("}"):
                return table, rest[1:]
            key = re.match(r'("(?:[^"\\]|\\.)*"|\'[^\']*\'|[A-Za-z0-9_-]+)\s*=', rest)
            if not key:
                raise ValueError("bad inline table")
            value, rest = toml_value(rest[key.end():])
            table[key.group(1).strip("\"'")] = value
    match = re.match(r"[^\s,\]}#]+", text)
    if not match:
        raise ValueError("bad value")
    return match.group(0), text[match.end():]


TOML_KEY = r'(?:"(?:[^"\\]|\\.)*"|\'[^\']*\'|[A-Za-z0-9_-]+)'
TOML_PATH = rf"{TOML_KEY}(?:\s*\.\s*{TOML_KEY})*"


def toml_path(text):
    return [part.strip("\"'") for part in re.findall(TOML_KEY, text)]


def toml_table(root, parts):
    for part in parts:
        root = root.setdefault(part, {})
        if not isinstance(root, dict):
            raise ValueError("key is not a table")
    return root


def parse_toml(text):
    """Enough TOML for MCP settings when tomllib is unavailable."""
    data, table, pending = {}, None, ""
    table = data
    for raw in text.splitlines():
        line = raw.strip()
        if not pending and (not line or line.startswith("#")):
            continue
        if not pending and line.startswith("[["):
            table = {}  # arrays of tables hold no MCP servers
            continue
        if not pending and line.startswith("["):
            header = re.match(rf"^\[\s*({TOML_PATH})\s*\]", line)
            if not header:
                raise ValueError("bad table header")
            table = toml_table(data, toml_path(header.group(1)))
            continue
        pending += raw + "\n"
        key = re.match(rf"^\s*({TOML_PATH})\s*=\s*", pending)
        if not key:
            raise ValueError("bad key")
        try:
            value, _ = toml_value(pending[key.end():])
        except ValueError:
            if pending.count("\n") > 2000:
                raise
            continue
        pending = ""
        parts = toml_path(key.group(1))
        toml_table(table, parts[:-1])[parts[-1]] = value
    if pending:
        raise ValueError("unterminated value")
    return data


def read_toml_mcp(path, label):
    text = read(path, label)
    if text is None:
        return
    try:
        parsed = tomllib.loads(text) if tomllib and not os.environ.get("AUDIT_NO_TOMLLIB") else parse_toml(text)
    except ERRORS as error:
        unreadable(label, error, "warning")
        return
    add_servers(parsed.get("mcp_servers"), label)


def hook_program(command):
    """The program's base name; never an assignment, an argument, or part of a substitution."""
    try:
        words = shlex.split(command)
    except ValueError:
        return "?"
    while words and re.match(r"^\w+=", words[0]):
        if re.search(r"[$`(]", words[0]):  # the value may span several words
            return "?"
        words.pop(0)
    program = os.path.basename(words[0]) if words else "?"
    return program if re.fullmatch(r"[\w.+@-]+", program) else "?"


for directory, _, files in walk(target):
    if ".mcp.json" in files:
        read_json_mcp(directory / ".mcp.json", rel(directory / ".mcp.json"))
for name, reader in ((".cursor/mcp.json", read_jsonc_mcp), (".vscode/mcp.json", read_vscode_mcp), (".codex/config.toml", read_toml_mcp)):
    path = target / name
    if path.exists() or path.is_symlink():
        reader(path, name)

# Hooks: event and the program's base name only, never arguments.
for name in (".claude/settings.json", ".claude/settings.local.json"):
    path = target / name
    if not path.exists():
        continue
    settings = as_dict(load_json(path, name))
    report_secrets("settings:env", name, setting_secrets(as_dict(settings.get("env"))))
    for event, entries in sorted(as_dict(settings.get("hooks")).items()):
        for entry in as_list(entries):
            for hook in as_list(as_dict(entry).get("hooks")):
                program = hook_program(str(as_dict(hook).get("command") or as_dict(hook).get("type") or "?"))
                add("info", "hooks", name, f"{event}: {program}")
    for plugin, enabled in sorted(as_dict(settings.get("enabledPlugins")).items()):
        if enabled is True and str(plugin).startswith("superpowers@"):
            add("info", "methodology-tools", name, f"Superpowers ({plugin})")

# The playbook's shared maps and the task artifacts the workflow commits (tests and acceptance plan records) must be
# committable: warn when git would ignore new files in docs/agent/, or only in docs/agent/tasks/. Probe ordinary Markdown
# paths with --no-index, so neither tracked files nor dotfile rules change the answer. Run git with a clean environment
# and fsmonitor disabled, so nothing configured in the target repository executes.
import subprocess
git_env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
git_env.update({"LC_ALL": "C", "LANG": "C"})


def git_ignores(relative):
    probe = subprocess.run(
        ["git", "-c", "core.fsmonitor=false", "-C", str(target), "check-ignore", "--no-index", "-q", relative],
        capture_output=True, text=True, timeout=20, env=git_env,
    )
    if probe.returncode not in (0, 1) and "not a git repository" not in probe.stderr:
        add("info", "unreadable", "git", "check-ignore failed")
    return probe.returncode == 0


try:
    if git_ignores("docs/agent/audit-probe.md"):
        add("warning", "agent-docs-ignored", "docs/agent/", "git ignores new files in docs/agent/; re-include it (when docs/ itself is ignored: `docs/*`, then `!docs/agent/` and `!docs/adr/`), then run the audit again")
    elif git_ignores("docs/agent/tasks/audit-probe.md"):
        add("warning", "agent-tasks-ignored", "docs/agent/tasks/", "git ignores task folders, so the tests and acceptance plan commits cannot include task artifacts; re-include them or record where those artifacts go")
except FileNotFoundError:
    add("info", "unreadable", "git", "git unavailable")
except ERRORS + (subprocess.SubprocessError,) as error:
    unreadable("git", error)

# Methodology markers.
for marker, tool in MARKERS.items():
    if (target / marker).is_dir():
        add("info", "methodology-tools", marker, tool)

# User-level setup, only with --global. Labels never contain a home path.
if use_global:
    home = Path(os.environ.get("HOME", "/nonexistent"))
    for source, relative in (("agents-skills", ".agents/skills"), ("claude-skills", ".claude/skills"), ("codex-skills", ".codex/skills"), ("cursor-skills", ".cursor/skills")):
        if (home / relative).is_dir():
            collect_skills(home / relative, lambda p, s=source: f"user-level:{s}:{p.parent.name}", user=True)
    user_settings = home / ".claude/settings.json"
    enabled = as_dict(as_dict(load_json(user_settings, "user-level:claude-settings")).get("enabledPlugins")) if user_settings.exists() else {}
    installed_file = home / ".claude/plugins/installed_plugins.json"
    installed = as_dict(as_dict(load_json(installed_file, "user-level:claude-plugins")).get("plugins")) if installed_file.exists() else {}
    for plugin, on in sorted(enabled.items()):
        if on is not True:
            continue
        if str(plugin).startswith("superpowers@"):
            add("info", "methodology-tools", f"user-level:claude-plugin:{plugin}", "Superpowers")
        for install in as_list(installed.get(plugin)):
            install = as_dict(install)
            install_path = install.get("installPath")
            if not isinstance(install_path, str) or not os.path.isabs(install_path):
                continue
            project = install.get("projectPath")
            if install.get("scope") in ("project", "local") and (not isinstance(project, str) or Path(project).resolve() != target.resolve()):
                continue
            if (Path(install_path) / "skills").is_dir():
                version = install.get("version")
                label = f"user-level:claude-plugin:{plugin}" + (f"@{version}" if isinstance(version, str) and version else "")
                collect_skills(Path(install_path) / "skills", lambda p, label=label: label, user=True)
    for relative, reader, label in ((".cursor/mcp.json", read_jsonc_mcp, "user-level:cursor-mcp"), (".codex/config.toml", read_toml_mcp, "user-level:codex-mcp")):
        if (home / relative).exists():
            reader(home / relative, label)
    if (home / ".claude.json").exists():
        state = as_dict(load_json(home / ".claude.json", "user-level:claude-mcp"))
        add_servers(state.get("mcpServers"), "user-level:claude-mcp")
        for project, data in as_dict(state.get("projects")).items():
            if Path(project) in (target, target.resolve()):
                add_servers(as_dict(data).get("mcpServers"), "user-level:claude-mcp (this project)")

# Cross-location comparisons.
for name, copies in sorted(skills.items()):
    if len(copies) < 2:
        continue
    places = ", ".join(sorted({label for label, _, _ in copies}))
    repo = [content for _, content, user in copies if not user]
    user = [content for _, content, user in copies if user]
    if len(set(repo)) > 1 or (not repo and len(set(user)) > 1):
        add("warning", "skill-duplicate", f"skill:{name}", places)
    elif repo and user and set(user) != set(repo) and not all(is_playbook_skill(c) for c in repo + user):
        add("warning", "skill-shadow", f"skill:{name}", places)
    else:
        add("info", "skill-mirror", f"skill:{name}", places)

for name, entries in sorted(servers.items()):
    if len(entries) > 1:
        places = ", ".join(sorted(label for label, _ in entries))
        level = "info" if len({definition for _, definition in entries}) == 1 else "warning"
        add(level, "mcp-duplicate", f"mcp:{name}", places)


def table_cells(line):
    cells, current, in_code = [], "", False
    for char in line.strip().strip("|"):
        if char == "`":
            in_code = not in_code
        if char == "|" and not in_code:
            cells.append(current.strip().strip("`"))
            current = ""
        else:
            current += char
    cells.append(current.strip().strip("`"))
    return cells


# Findings the owner decided to keep are reported as accepted and do not fail the audit.
accepted = set()
decisions = target / "docs/agent/integrations.md"
decisions_text = read(decisions, "docs/agent/integrations.md") if decisions.exists() else None
in_section, header = False, None
for line in (decisions_text or "").splitlines():
    if line.startswith("## "):
        in_section, header = line.strip() == "## AI setup audit", None
        continue
    if not in_section or not line.lstrip().startswith("|"):
        header = None if in_section and not line.strip() else header
        continue
    cells = table_cells(line)
    if header is None:
        header = cells
    elif {"Kind", "Location", "Decision"} <= set(header) and not set("".join(cells)) <= set("-: "):
        row = dict(zip(header, cells))
        if row.get("Decision", "").lower() == "keep":
            accepted.add((row.get("Kind", ""), row.get("Location", "")))
findings = {("info", k, l, f"(accepted) {d}") if lv == "warning" and (k, l) in accepted else (lv, k, l, d) for lv, k, l, d in findings}

for level, kind, location, detail in sorted(findings, key=lambda f: (f[0] != "warning", f[1], f[2], f[3])):
    print(f"{level}\t{kind}\t{location}\t{detail}")
raise SystemExit(1 if any(f[0] == "warning" for f in findings) else 0)
PY
