---
description: Initialize this repository's agent workflow from the installed Agent Playbook plugin
argument-hint: "[agents, e.g. claude,codex] [user-audit]"
disable-model-invocation: true
---

Initialize the agent workflow in the current repository with the Agent Playbook.

The playbook is the installed plugin copy at `${CLAUDE_PLUGIN_ROOT}`. Use it instead of cloning:

- Playbook source: `https://github.com/Kost927/agent-playbook`
- Playbook revision: `v` followed by the `version` in `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json` (for example `v0.8.0`).
- Read `${CLAUDE_PLUGIN_ROOT}/bootstrap.md` in full and follow it. Every playbook path it names (templates, including `templates/skills/`, roles, scripts) is under `${CLAUDE_PLUGIN_ROOT}`. Run playbook scripts from there with this repository's path as `--repo` or as the target argument.
- The target is the current working directory (`git rev-parse --show-toplevel`), never the plugin directory.

Arguments: `$ARGUMENTS`
- A comma-separated agent list (`claude`, `codex`, `cursor`) names the agents to configure; without one, detect them as `bootstrap.md` describes.
- `user-audit` allows reading user-level AI setup (names and descriptions only) for the audit; without it, ask the one permission question from `audit.md` as `bootstrap.md` describes.

Inspect the repository before changing files, preserve existing instructions and manual additions, derive capability workstreams from repository evidence, and finish with the final diff and validation results.
