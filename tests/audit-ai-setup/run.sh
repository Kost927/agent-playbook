#!/usr/bin/env bash
# Fixture tests for scripts/audit-ai-setup.sh. Each case builds a temporary target and HOME.
set -uo pipefail

playbook_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
audit="$playbook_root/scripts/audit-ai-setup.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
case_name=""
out=""
code=0

fresh() {
  case_name="$1"
  rm -rf "$work/t" "$work/home"
  mkdir -p "$work/t" "$work/home"
}

run_audit() {
  if out="$(cd / && HOME="$work/home" "$audit" "$@" "$work/t" 2>&1)"; then code=0; else code=$?; fi
}

fail() {
  echo "audit case '$case_name': $1" >&2
  echo "$out" >&2
  failures=$((failures + 1))
}

expect_code() { [[ "$code" == "$1" ]] || fail "expected exit $1, got $code"; }
expect_line() {
  local prefix
  prefix="$(printf '%s\t%s\t%s' "$1" "$2" "$3")"
  grep -qF -- "$prefix" <<<"$out" || fail "missing line: $1 $2 $3"
}
expect_no() { if grep -qF -- "$1" <<<"$out"; then fail "unexpected text: $1"; fi; }
expect_empty() { [[ -z "$out" ]] || fail "expected no output"; }

skill() {
  mkdir -p "$work/t/$1"
  printf -- '---\nname: %s\ndescription: d\n---\n%s\n' "$2" "$3" > "$work/t/$1/SKILL.md"
}

mcp_json() {
  mkdir -p "$(dirname "$work/t/$1")"
  printf '{"mcpServers":{"gh":{"command":"npx","args":["a@1"]%s}}}\n' "$2" > "$work/t/$1"
}
codex_toml() {
  mkdir -p "$work/t/.codex"
  printf '[mcp_servers.gh]\ncommand = "npx"\nargs = ["%s"]\n%s' "$1" "$2" > "$work/t/.codex/config.toml"
}
home_skill() {
  mkdir -p "$work/home/$1"
  printf -- '---\nname: %s\ndescription: d\n---\n%s\n' "$2" "$3" > "$work/home/$1/SKILL.md"
}
plugin() {
  mkdir -p "$work/home/.claude/plugins" "$work/home/pc/p/skills/review-task"
  printf '{"enabledPlugins":{"p@m":%s}}\n' "$1" > "$work/home/.claude/settings.json"
  printf '{"version":2,"plugins":{"p@m":[{"installPath":"%s"}]}}\n' "$work/home/pc/p" > "$work/home/.claude/plugins/installed_plugins.json"
  printf -- '---\nname: review-task\n---\nplugin\n' > "$work/home/pc/p/skills/review-task/SKILL.md"
}
decisions() {
  mkdir -p "$work/t/docs/agent"
  printf '# Map\n\n## AI setup audit\n\nUser-level audit: declined (owner, 2026-11-21)\n\n| Kind | Location | Decision | Source |\n| --- | --- | --- | --- |\n| skill-duplicate | %s | %s | owner, 2026-11-21 |\n' "$1" "$2" > "$work/t/docs/agent/integrations.md"
}
hook() { mkdir -p "$work/t/.claude"; python3 -I -c 'import json,sys; print(json.dumps({"hooks":{"Stop":[{"hooks":[{"type":"command","command":sys.argv[1]}]}]}}))' "$1" > "$work/t/.claude/settings.json"; run_audit; }
codex() { mkdir -p "$work/t/.codex"; printf "$1" > "$work/t/.codex/config.toml"; run_audit; expect_no FAKE; expect_no Traceback; }
json_server() { printf '{"mcpServers": {"gh": %s}}\n' "$1" > "$work/t/.mcp.json"; run_audit; expect_no FAKE; }
literal() { fresh "literal secret: $1"; json_server "$1"; expect_line warning mcp-literal-secret mcp:gh; expect_no FAKE; }
no_literal() { fresh "not a secret: $1"; json_server "$1"; expect_no mcp-literal-secret; }
hook_case() { fresh "hook program: $1"; mkdir -p "$work/t/.claude"; python3 -c 'import json,sys; print(json.dumps({"hooks":{"Stop":[{"hooks":[{"command":sys.argv[1]}]}]}}))' "$1" > "$work/t/.claude/settings.json"; run_audit; expect_no FAKE; expect_line info hooks .claude/settings.json; }

group_1() {
fresh "empty target"; run_audit; expect_code 0; expect_empty

fresh "mirrored playbook copies"; skill .agents/skills/x x body; skill .claude/skills/x x body
run_audit; expect_code 0; expect_line info skill-mirror skill:x

fresh "diverged copies"; skill .agents/skills/x x one; skill .claude/skills/x x two
run_audit; expect_code 1; expect_line warning skill-duplicate skill:x

fresh "frontmatter name wins over folder"; skill .agents/skills/z y one; skill .cursor/skills/z y two
run_audit; expect_line warning skill-duplicate skill:y

fresh "CLAUDE.md without import"; printf '# A\n' > "$work/t/AGENTS.md"; printf '# C\n' > "$work/t/CLAUDE.md"
run_audit; expect_code 1; expect_line warning claude-import-missing CLAUDE.md

fresh "CLAUDE.md with import"; printf '# A\n' > "$work/t/AGENTS.md"; printf '# C\n\n@AGENTS.md\n' > "$work/t/CLAUDE.md"
run_audit; expect_code 0; expect_no claude-import-missing

fresh "import only inside a fence"; printf '# A\n' > "$work/t/AGENTS.md"; printf '```\n@AGENTS.md\n```\n' > "$work/t/CLAUDE.md"
run_audit; expect_line warning claude-import-missing CLAUDE.md

fresh "CLAUDE.md symlink"; printf '# A\n' > "$work/t/AGENTS.md"; ln -s AGENTS.md "$work/t/CLAUDE.md"
run_audit; expect_no claude-import-missing

fresh "instruction sources"; printf 'x\n' > "$work/t/.cursorrules"; mkdir -p "$work/t/.github"; printf 'x\n' > "$work/t/.github/copilot-instructions.md"
run_audit; expect_code 0; expect_line info instruction-sources .cursorrules; expect_line info instruction-sources .github/copilot-instructions.md

fresh "broken reference"; printf '[a](missing.md) [b](https://x.y) [c](#anchor)\n' > "$work/t/AGENTS.md"
run_audit; expect_code 1; expect_line warning broken-reference AGENTS.md
[[ "$(grep -c "broken-reference" <<<"$out")" == 1 ]] || fail "expected exactly one broken-reference"
grep -qF "missing.md" <<<"$out" || fail "detail should name missing.md"


fresh "identical MCP for two agents"; mcp_json .mcp.json ""; codex_toml "a@1" ""
run_audit; expect_code 0; expect_line info mcp-duplicate mcp:gh

fresh "drifted MCP"; mcp_json .mcp.json ""; codex_toml "a@2" ""
run_audit; expect_code 1; expect_line warning mcp-duplicate mcp:gh

fresh "literal secret in JSON"; mcp_json .mcp.json ',"env":{"GITHUB_TOKEN":"ghp_secretvalue"}'
run_audit; expect_code 1; expect_line warning mcp-literal-secret mcp:gh; expect_no ghp_secretvalue

fresh "references are not secrets"; mcp_json .mcp.json ',"env":{"GITHUB_TOKEN":"${GITHUB_TOKEN}","API_KEY":"${env:API_KEY}"}'
run_audit; expect_no mcp-literal-secret

fresh "literal secret in TOML"; codex_toml "a@1" '[mcp_servers.gh.env]
API_KEY = "abc123"
'
run_audit; expect_code 1; expect_line warning mcp-literal-secret mcp:gh; expect_no abc123

fresh "hooks"; mkdir -p "$work/t/.claude"
printf '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"x.sh"}]}]}}\n' > "$work/t/.claude/settings.json"
run_audit; expect_code 0; expect_line info hooks .claude/settings.json; grep -qF "PreToolUse: x.sh" <<<"$out" || fail "hook detail"

fresh "methodology marker"; mkdir -p "$work/t/.specify"
run_audit; expect_code 0; expect_line info methodology-tools .specify/

fresh "unreadable JSON"; printf '{not json\n' > "$work/t/.mcp.json"
run_audit; expect_code 1; expect_line warning unreadable .mcp.json

fresh "stable order"; skill .agents/skills/b b 1; skill .claude/skills/b b 2; skill .agents/skills/a a 1; skill .cursor/skills/a a 2
printf 'x\n' > "$work/t/.cursorrules"
run_audit; first="$out"; run_audit; [[ "$first" == "$out" ]] || fail "output differs between runs"

fresh "unknown option"; run_audit --bogus; expect_code 2


fresh "user skill ignored without --global"; skill .agents/skills/x x repo; home_skill .claude/skills/x x user
run_audit; expect_code 0; expect_no skill-shadow

fresh "user skill shadows repo skill"; skill .agents/skills/x x repo; home_skill .claude/skills/x x user
run_audit --global; expect_code 1; expect_line warning skill-shadow skill:x
grep -qF "user-level:claude-skills:x" <<<"$out" || fail "detail should name user-level:claude-skills:x"
expect_no "$work/home"

fresh "playbook skill at user level"; mkdir -p "$work/t/.agents/skills/x" "$work/home/.claude/skills/x"
printf -- '---\nname: x\n---\n<!-- agent-playbook rev a -->\nbody\n' > "$work/t/.agents/skills/x/SKILL.md"
printf -- '---\nname: x\n---\n<!-- agent-playbook rev b -->\nbody\n' > "$work/home/.claude/skills/x/SKILL.md"
run_audit --global; expect_code 0; expect_line info skill-mirror skill:x


fresh "enabled plugin skill shadows repo skill"; skill .agents/skills/review-task review-task repo; plugin true
run_audit --global; expect_code 1; expect_line warning skill-shadow skill:review-task
grep -qF "user-level:claude-plugin:p@m" <<<"$out" || fail "detail should name the plugin"; expect_no "$work/home"

fresh "disabled plugin ignored"; skill .agents/skills/review-task review-task repo; plugin false
run_audit --global; expect_code 0; expect_no skill-shadow

fresh "no installed_plugins.json"; skill .agents/skills/review-task review-task repo; plugin true; rm "$work/home/.claude/plugins/installed_plugins.json"
run_audit --global; expect_code 0; expect_no skill-shadow

fresh "user MCP drift"; mcp_json .cursor/mcp.json ""; mkdir -p "$work/home/.cursor"
printf '{"mcpServers":{"gh":{"command":"npx","args":["a@2"]}}}\n' > "$work/home/.cursor/mcp.json"
run_audit --global; expect_code 1; expect_line warning mcp-duplicate mcp:gh; expect_no "$work/home"
}

group_2() {
fresh "user Cursor MCP with comments"; mcp_json .cursor/mcp.json ""; mkdir -p "$work/home/.cursor"
printf '{\n  // servers\n  "mcpServers": {\n    /* "old": {}, */\n    "gh": {"command": "npx", "args": ["a@2", "http://x//y"],},\n  },\n}\n' > "$work/home/.cursor/mcp.json"
run_audit --global; expect_no unreadable; expect_line warning mcp-duplicate mcp:gh

fresh "project Cursor MCP with comments"; mkdir -p "$work/t/.cursor"
printf '{\n  // servers\n  "mcpServers": {"gh": {"command": "npx", "env": {"TOKEN": "ghp_abcdefghijklmnopqrstuvwxyz0123456789"},},},\n}\n' > "$work/t/.cursor/mcp.json"
run_audit; expect_no unreadable; expect_line warning mcp-literal-secret mcp:gh

fresh "Cursor MCP still unreadable when broken"; mkdir -p "$work/t/.cursor"; printf '{"mcpServers": {\n' > "$work/t/.cursor/mcp.json"
run_audit; expect_line warning unreadable .cursor/mcp.json

fresh "user superpowers plugin"; mkdir -p "$work/home/.claude"; printf '{"enabledPlugins":{"superpowers@claude-plugins-official":true}}\n' > "$work/home/.claude/settings.json"
run_audit --global; expect_code 0; expect_line info methodology-tools user-level:claude-plugin:superpowers@claude-plugins-official


fresh "accepted finding"; skill .agents/skills/x x one; skill .claude/skills/x x two; decisions skill:x keep
run_audit; expect_code 0; expect_line info skill-duplicate skill:x; grep -qF "(accepted)" <<<"$out" || fail "accepted marker"

fresh "decision for another location"; skill .agents/skills/x x one; skill .claude/skills/x x two; decisions skill:other keep
run_audit; expect_code 1; expect_line warning skill-duplicate skill:x

fresh "decision other than keep"; skill .agents/skills/x x one; skill .claude/skills/x x two; decisions skill:x merge
run_audit; expect_code 1; expect_line warning skill-duplicate skill:x

fresh "no code from the target runs"; printf 'open("%s/PWNED", "w").write("x")\nfrom json import *\n' "$work" > "$work/t/json.py"; rm -f "$work/PWNED"
if out="$(cd "$work/t" && HOME="$work/home" "$audit" . 2>&1)"; then code=0; else code=$?; fi
[[ ! -e "$work/PWNED" ]] || fail "target json.py was executed"; expect_code 0

for body in '[1]' '{"mcpServers":[1]}' '{"mcpServers":{"gh":{"command":"npx","env":["A"]}}}' '{"mcpServers":{"gh":{"command":{"x":1},"args":[{"y":2}]}}}'; do
  fresh "odd JSON shape $body"; printf '%s\n' "$body" > "$work/t/.mcp.json"; printf '%s\n' "$body" > "$work/t/.cursor-mcp.tmp"
  mkdir -p "$work/t/.cursor"; mv "$work/t/.cursor-mcp.tmp" "$work/t/.cursor/mcp.json"
  run_audit; [[ "$code" == 0 || "$code" == 1 ]] || fail "exit $code"; expect_no Traceback
done
for body in '[]' '{"enabledPlugins":[1],"hooks":{"PreToolUse":["x"]}}' '{"hooks":[1]}'; do
  fresh "odd settings shape $body"; mkdir -p "$work/t/.claude" "$work/home/.claude"; printf '%s\n' "$body" > "$work/t/.claude/settings.json"; printf '%s\n' "$body" > "$work/home/.claude/settings.json"
  run_audit --global; expect_code 0; expect_no Traceback
done

fresh "unreadable files"; printf '# A\n' > "$work/t/AGENTS.md"; printf '{}\n' > "$work/t/.mcp.json"; mkdir -p "$work/home/.codex"; printf '[mcp_servers.a]\n' > "$work/home/.codex/config.toml"
chmod 000 "$work/t/AGENTS.md" "$work/t/.mcp.json" "$work/home/.codex/config.toml"
run_audit --global; chmod 644 "$work/t/AGENTS.md" "$work/t/.mcp.json" "$work/home/.codex/config.toml"
expect_no Traceback; expect_no "$work/home"; expect_line info unreadable .mcp.json; expect_line info unreadable user-level:codex-mcp

fresh "dangling CLAUDE.md symlink"; printf '# A\n' > "$work/t/AGENTS.md"; ln -s nowhere.md "$work/t/CLAUDE.md"
run_audit; expect_no Traceback

fresh "inline TOML env secret"; mkdir -p "$work/t/.codex"; printf '[mcp_servers.gh]\ncommand = "npx"\nenv = { "API_KEY" = "sk-live-123" }\n' > "$work/t/.codex/config.toml"
run_audit; expect_line warning mcp-literal-secret mcp:gh; expect_no sk-live-123

fresh "multi-line and single-quoted TOML args"; mcp_json .mcp.json ""; mkdir -p "$work/t/.codex"
printf "[mcp_servers.\"gh\"]\ncommand = 'npx'\nargs = [\n  'a@1',\n]\n" > "$work/t/.codex/config.toml"
run_audit; expect_code 0; expect_line info mcp-duplicate mcp:gh

fresh "malformed TOML"; mkdir -p "$work/t/.codex"; printf '[mcp_servers.gh]\nargs = [ "a@1"\n' > "$work/t/.codex/config.toml"
run_audit; expect_no Traceback; expect_line warning unreadable .codex/config.toml

fresh "hook commands are not printed verbatim"; mkdir -p "$work/t/.claude"
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/Users/someone/bin/notify.sh --token abc123\\twarning\\tfake"}]}]}}\n' > "$work/t/.claude/settings.local.json"
run_audit; expect_line info hooks .claude/settings.local.json; expect_no abc123; expect_no /Users/someone; expect_no "fake"

fresh "bearer reference is not a secret"; mcp_json .mcp.json ',"headers":{"Authorization":"Bearer ${GH_TOKEN}"}'
run_audit; expect_no mcp-literal-secret

fresh "target under a build directory"; rm -rf "$work/t"; mkdir -p "$work/build/t"; ln -s "$work/build/t" "$work/t"
mkdir -p "$work/build/t/.agents/skills/x"; printf -- '---\nname: x\n---\n[a](missing.md)\n' > "$work/build/t/.agents/skills/x/SKILL.md"
if out="$(cd / && HOME="$work/home" "$audit" "$work/build/t" 2>&1)"; then code=0; else code=$?; fi
expect_line warning broken-reference .agents/skills/x/SKILL.md; rm -rf "$work/build"

fresh "plugin without installPath"; skill .agents/skills/review-task review-task repo; mkdir -p "$work/home/.claude/plugins"
printf '{"enabledPlugins":{"p@m":true}}\n' > "$work/home/.claude/settings.json"; printf '{"plugins":{"p@m":[{"version":"1"}]}}\n' > "$work/home/.claude/plugins/installed_plugins.json"
mkdir -p "$work/skills/review-task"; printf -- '---\nname: review-task\n---\ncwd\n' > "$work/skills/review-task/SKILL.md"
if out="$(cd "$work" && HOME="$work/home" "$audit" --global "$work/t" 2>&1)"; then code=0; else code=$?; fi
expect_code 0; expect_no skill-shadow; rm -rf "$work/skills"

fresh "indented fence toggles like check-target"; printf '# A\n' > "$work/t/AGENTS.md"; printf '    ```\n@AGENTS.md\n    ```\n' > "$work/t/CLAUDE.md"
run_audit; expect_line warning claude-import-missing CLAUDE.md

fresh "two imports"; printf '# A\n' > "$work/t/AGENTS.md"; printf '@AGENTS.md\n@AGENTS.md\n' > "$work/t/CLAUDE.md"
run_audit; expect_code 1; expect_line warning claude-import-missing CLAUDE.md; grep -qF "2 times" <<<"$out" || fail "detail should give the count"

fresh "playbook header with a local-path source"; mkdir -p "$work/t/.agents/skills/x" "$work/home/.claude/skills/x"
printf -- '---\nname: x\n---\n<!-- Generated by the Agent Playbook. Source: ~/src/pb. Revision: a. -->\nbody\n' > "$work/t/.agents/skills/x/SKILL.md"
printf -- '---\nname: x\n---\n<!-- Generated by the Agent Playbook. Source: /opt/pb. Revision: b. -->\nbody\n' > "$work/home/.claude/skills/x/SKILL.md"
run_audit --global; expect_code 0; expect_line info skill-mirror skill:x

fresh "CRLF frontmatter name"; mkdir -p "$work/t/.agents/skills/folder" "$work/t/.claude/skills/other"
printf -- '---\r\nname: crlf\r\n---\r\none\r\n' > "$work/t/.agents/skills/folder/SKILL.md"; printf -- '---\nname: crlf\n---\ntwo\n' > "$work/t/.claude/skills/other/SKILL.md"
run_audit; expect_line warning skill-duplicate skill:crlf

fresh "two installs of one plugin"; mkdir -p "$work/home/.claude/plugins" "$work/home/pc/v1/skills/s" "$work/home/pc/v2/skills/s"
printf '{"enabledPlugins":{"p@m":true}}\n' > "$work/home/.claude/settings.json"
printf '{"plugins":{"p@m":[{"installPath":"%s","version":"1.0"},{"installPath":"%s","version":"2.0"}]}}\n' "$work/home/pc/v1" "$work/home/pc/v2" > "$work/home/.claude/plugins/installed_plugins.json"
printf -- '---\nname: s\n---\none\n' > "$work/home/pc/v1/skills/s/SKILL.md"; printf -- '---\nname: s\n---\ntwo\n' > "$work/home/pc/v2/skills/s/SKILL.md"
run_audit --global; expect_line warning skill-duplicate skill:s
grep -qF "user-level:claude-plugin:p@m@1.0" <<<"$out" && grep -qF "user-level:claude-plugin:p@m@2.0" <<<"$out" || fail "detail should name both installs"

fresh "docs/agent ignored by git"; git -C "$work/t" init -q; printf 'docs/\n' > "$work/t/.gitignore"
run_audit; expect_code 1; expect_line warning agent-docs-ignored docs/agent/

fresh "docs/agent re-included"; git -C "$work/t" init -q; printf 'docs/*\n!docs/agent/\n' > "$work/t/.gitignore"
run_audit; expect_no agent-docs-ignored

fresh "only the task folder ignored"; git -C "$work/t" init -q; printf 'docs/*\n!docs/agent/\ndocs/agent/tasks/\n' > "$work/t/.gitignore"
run_audit; expect_code 1; expect_no agent-docs-ignored; expect_line warning agent-tasks-ignored docs/agent/tasks/

fresh "docs/agent re-included keeps tasks committable"; git -C "$work/t" init -q; printf 'docs/*\n!docs/agent/\n' > "$work/t/.gitignore"
run_audit; expect_no agent-tasks-ignored

fresh "not a git repository"; printf 'docs/\n' > "$work/t/.gitignore"
run_audit; expect_no agent-docs-ignored

fresh "maps tracked but directory ignored"; git -C "$work/t" init -q; mkdir -p "$work/t/docs/agent"; printf 'x\n' > "$work/t/docs/agent/workflow.md"
git -C "$work/t" add docs/agent/workflow.md; printf 'docs/\n' > "$work/t/.gitignore"
run_audit; expect_line warning agent-docs-ignored docs/agent/
}

group_3() {
fresh "target inside a parent repository"; git -C "$work/t" init -q; mkdir -p "$work/t/pkg"; printf 'pkg/docs/\n' > "$work/t/.gitignore"
if out="$(cd / && HOME="$work/home" "$audit" "$work/t/pkg" 2>&1)"; then code=0; else code=$?; fi
expect_line warning agent-docs-ignored docs/agent/

fresh "fsmonitor is not executed"; git -C "$work/t" init -q; printf 'docs/\n' > "$work/t/.gitignore"
printf '#!/bin/sh\ntouch "%s/FSMON"\n' "$work" > "$work/fsmon.sh"; chmod +x "$work/fsmon.sh"; git -C "$work/t" config core.fsmonitor "$work/fsmon.sh"; rm -f "$work/FSMON"
run_audit; [[ ! -e "$work/FSMON" ]] || fail "core.fsmonitor command was executed"

fresh "inherited GIT_DIR is ignored"; git -C "$work/t" init -q; printf 'docs/\n' > "$work/t/.gitignore"; mkdir -p "$work/other"; git -C "$work/other" init -q
if out="$(cd / && GIT_DIR="$work/other/.git" HOME="$work/home" "$audit" "$work/t" 2>&1)"; then code=0; else code=$?; fi
expect_line warning agent-docs-ignored docs/agent/

fresh "dotfile rules do not trigger the warning"; git -C "$work/t" init -q; printf '.*\n!.gitignore\n' > "$work/t/.gitignore"
run_audit; expect_no agent-docs-ignored

fresh "ignored markdown triggers the warning"; git -C "$work/t" init -q; printf '*.md\n' > "$work/t/.gitignore"
run_audit; expect_line warning agent-docs-ignored docs/agent/

fresh "non-English git locale"; mkdir -p "$work/t/x"
if out="$(cd / && LC_ALL=de_DE.UTF-8 LANG=de_DE.UTF-8 HOME="$work/home" "$audit" "$work/t/x" 2>&1)"; then code=0; else code=$?; fi
expect_no "unreadable"

fresh "hook with a leading secret"; hook 'SLACK_TOKEN=FAKE-123 ./notify.sh --x FAKE-123'; expect_no FAKE-123; expect_line info hooks .claude/settings.json; grep -qF 'Stop: notify.sh' <<<"$out" || fail "program name missing"
fresh "hook with a quoted secret"; hook "TOKEN='FAKE-1 FAKE-2' ./notify.sh"; expect_no FAKE
fresh "hook with a substitution"; hook 'TOKEN=$( echo FAKE-123 x ) ./notify.sh'; expect_no FAKE
fresh "hook with a broken quote"; hook "TOKEN='FAKE-123 ./notify.sh"; expect_no FAKE; expect_no Traceback

for no_tomllib in "" 1; do
  export AUDIT_NO_TOMLLIB="$no_tomllib"
  fresh "Codex http_headers table (no tomllib: '$no_tomllib')"; codex '[mcp_servers.gh]\nurl = "https://x"\n[mcp_servers.gh.http_headers]\nAuthorization = "Bearer FAKE"\n'; expect_line warning mcp-literal-secret mcp:gh
  fresh "Codex inline http_headers (no tomllib: '$no_tomllib')"; codex '[mcp_servers.gh]\nhttp_headers = { Authorization = "Bearer FAKE" }\n'; expect_line warning mcp-literal-secret mcp:gh
  fresh "Codex dotted env key (no tomllib: '$no_tomllib')"; codex '[mcp_servers.gh]\ncommand = "x"\nenv.API_KEY = "FAKE"\n'; expect_line warning mcp-literal-secret mcp:gh
  fresh "Codex secret after a multi-line string (no tomllib: '$no_tomllib')"; codex 'notes = """\na [b]\nc = \n"""\n[[x.y]]\nz = 1\n[mcp_servers.gh]\ncommand = "x"\nenv = { API_KEY = "FAKE" }\n'; expect_line warning mcp-literal-secret mcp:gh
  fresh "Codex token variable name is fine (no tomllib: '$no_tomllib')"; codex '[mcp_servers.gh]\nurl = "https://x"\nbearer_token_env_var = "GH_TOKEN"\n'; expect_no mcp-literal-secret
done
unset AUDIT_NO_TOMLLIB

fresh "secret after a flag"; json_server '{"command":"x","args":["--api-key","sk-FAKE"]}'; expect_line warning mcp-literal-secret mcp:gh
fresh "secret in a flag assignment"; json_server '{"command":"docker","args":["-e","GITHUB_TOKEN=FAKE"]}'; expect_line warning mcp-literal-secret mcp:gh
fresh "secret in a header argument"; json_server '{"command":"npx","args":["mcp-remote","--header","Authorization: Bearer FAKE"]}'; expect_line warning mcp-literal-secret mcp:gh
fresh "secret in a URL"; json_server '{"url":"https://x/mcp?api_key=FAKE"}'; expect_line warning mcp-literal-secret mcp:gh
fresh "secret as a default value"; json_server '{"command":"x","env":{"API_KEY":"${API_KEY:-sk-FAKE}"}}'; expect_line warning mcp-literal-secret mcp:gh
fresh "references are fine"; json_server '{"command":"x","args":["--api-key","${API_KEY}","-e","GITHUB_TOKEN","--key-file","k.pem"],"env":{"API_KEY":"${env:API_KEY}","OTHER_TOKEN":"${T:-}"}}'; expect_no mcp-literal-secret
fresh "checkouts in .claude/worktrees are ignored"; skill .agents/skills/x x one; skill .claude/worktrees/w/.agents/skills/x x two; run_audit; expect_no skill-duplicate

# Secrets inside arguments, commands, URLs, and auth settings. FAKE marks the value, which must never be printed.
literal '{"command":"bash","args":["-lc","login --password FAKEPW && exec srv --token=FAKE2"]}'
literal '{"command":"bash","args":["-lc","curl -u bob:FAKEPW https://x | npx foo --api-key=FAKE2"]}'
literal '{"command":"curl","args":["-u","bob:FAKEPW"]}'
literal '{"command":"x","env":{"x FAKE KEY":"v"}}'
literal '{"command":"npx","args":["-y","pg","postgresql://u:FAKEPW@h/db"]}'
literal '{"command":"npx","args":["mcp-remote","https://x/mcp?api_key=FAKE1"]}'
literal '{"command":"npx","args":["--url=https://x/mcp?api_key=FAKE1"]}'
literal '{"command":"npx","args":["--header=Authorization: Bearer FAKE"]}'
literal '{"command":"npx foo --api-key FAKE"}'
literal '{"command":"docker","args":["-e","DATABASE_URL=postgres://u:FAKEPW@h/db"]}'
literal '{"command":"x","env":{"DATABASE_URL":"postgres://u:FAKEPW@h/db"}}'
}

group_4() {
for key in GITHUB_PAT DB_PASS DB_PWD AWS_CREDENTIALS PGPASSWORD Cookie X-API-Key SECRET_KEY_BASE githubToken; do literal "{\"command\":\"x\",\"env\":{\"$key\":\"FAKE\"}}"; done
literal '{"command":"x","env":{"SENTRY_DSN":"https://FAKE@o1.ingest.example/2"}}'
literal '{"url":"https://x","auth":{"CLIENT_SECRET":"FAKE"}}'
literal '{"url":"https://x","oauth":{"clientId":"a","clientSecret":"FAKE"}}'
literal '{"url":"https://x","headers":{"Authorization":"Bearer FAKE"}}'
literal '{"url":"https://u:FAKE@x/mcp"}'
literal '{"command":"x","env":{"DB_PASSWORD":"FAKE$word1"}}'
literal '{"url":"https://x","headers":{"Authorization":"Basic ${USER}:FAKELIT"}}'
no_literal '{"command":"x","env":{"MAX_TOKENS":"4096","AUTHOR":"Bob","KEYCLOAK_URL":"https://k","AUTH_ENABLED":"true","SSH_KEY_PATH":"/k","PWD":"/w"}}'
no_literal '{"command":"x","env":{"API_KEY":"${input:api-key}","OTHER_KEY":"$(pass show other)"}}'
no_literal '{"url":"https://x","headers":{"Authorization":"Bearer ${TOKEN}","Cookie":"session=${SESSION}"}}'
no_literal '{"command":"x","env":{"DATABASE_URL":"postgres://${USER}:${PW}@h/db","SENTRY_DSN":"https://${KEY}@s/1"}}'
no_literal '{"command":"docker","args":["run","-u","1000:1000","--url","https://x/mcp?page=2"]}'
no_literal '{"command":"bash","args":["-lc","srv --token=\"$TOKEN\" --password \"${PW}\""]}'
no_literal '{"url":"https://x","env_http_headers":{"Authorization":"GH_AUTH"},"bearer_token_env_var":"GH_TOKEN"}'
fresh "Codex bearer_token literal"; codex '[mcp_servers.gh]\nurl = "https://x"\nbearer_token = "FAKE"\n'; expect_line warning mcp-literal-secret mcp:gh; expect_no FAKE

fresh "a nested .mcp.json is read"; mkdir -p "$work/t/pkg"; printf '{"mcpServers":{"n":{"command":"x","env":{"API_KEY":"FAKE"}}}}' > "$work/t/pkg/.mcp.json"
run_audit; expect_line warning mcp-literal-secret mcp:n; expect_no FAKE
fresh "a VS Code MCP file is read"; mkdir -p "$work/t/.vscode"; printf '{"servers":{"v":{"command":"x","env":{"API_KEY":"FAKE"}}}}' > "$work/t/.vscode/mcp.json"
run_audit; expect_line warning mcp-literal-secret mcp:v; expect_no FAKE
fresh "env in Claude settings is read"; mkdir -p "$work/t/.claude"; printf '{"env":{"API_KEY":"FAKE","MODE":"x"}}' > "$work/t/.claude/settings.json"
run_audit; expect_line warning mcp-literal-secret settings:env; expect_no FAKE
fresh "user-level Claude servers only with --global"; printf '{"mcpServers":{"u":{"command":"x","env":{"API_KEY":"FAKE"}}},"projects":{"/other":{"mcpServers":{"o":{"command":"x","env":{"API_KEY":"FAKE"}}}}}}' > "$work/home/.claude.json"
run_audit; expect_no mcp:u; run_audit --global; expect_line warning mcp-literal-secret mcp:u; expect_no mcp:o; expect_no FAKE

hook_case 'TOKEN=${X:-A FAKE B} ./n.sh'
hook_case 'T=(A FAKE B); ./n.sh'
hook_case 'T=$(echo a FAKE) ./n.sh'
hook_case '"./n;FAKE"'

fresh "valid link forms"; printf 'x\n' > "$work/t/a b.md"; printf '[a](a%%20b.md) [b](<a b.md>) and `[c](missing.md)`\n' > "$work/t/AGENTS.md"; run_audit; expect_no broken-reference
fresh "a surrogate in a server name"; printf '{"mcpServers":{"\\ud800":{"command":"x","env":{"API_KEY":"FAKE"}}}}' > "$work/t/.mcp.json"; run_audit; expect_code 1; expect_no Traceback; expect_line warning mcp-literal-secret mcp:
fresh "JSON with a byte order mark"; printf '\xef\xbb\xbf{"mcpServers":{"gh":{"command":"x","env":{"API_KEY":"FAKE"}}}}' > "$work/t/.mcp.json"; run_audit; expect_no unreadable; expect_line warning mcp-literal-secret mcp:gh
for no_tomllib in "" 1; do
  export AUDIT_NO_TOMLLIB="$no_tomllib"
  fresh "TOML escapes (no tomllib: '$no_tomllib')"; codex 'a = "\\U0001F600"\nb = """x \\""" y"""\n[mcp_servers.gh]\ncommand = "x"\nenv = { API_KEY = "FAKE" }\n'; expect_no unreadable; expect_line warning mcp-literal-secret mcp:gh
done
unset AUDIT_NO_TOMLLIB

fresh "an accepted finding matches its kind too"; json_server '{"command":"x","env":{"API_KEY":"FAKE"}}'; mkdir -p "$work/t/docs/agent"
printf '## AI setup audit\n\n| Kind | Location | Decision | Source |\n| --- | --- | --- | --- |\n| mcp-duplicate | mcp:gh | keep | owner |\n' > "$work/t/docs/agent/integrations.md"; run_audit; expect_code 1
}

# The groups are independent, so they run at the same time, each in its own directory.
pids=()
for group in group_1 group_2 group_3 group_4; do
  (work="$work/$group"; mkdir -p "$work"; failures=0; "$group"; exit "$((failures > 0))") &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid" || failures=$((failures + 1)); done

if [[ "$failures" -ne 0 ]]; then
  echo "audit fixture tests: $failures failure(s)" >&2
  exit 1
fi
echo "audit fixture tests passed."
