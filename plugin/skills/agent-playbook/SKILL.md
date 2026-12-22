---
name: agent-playbook
description: Start or update the Agent Playbook workflow in the current repository from this installed plugin. Use when asked to initialize, set up, or update the agent workflow with the agent playbook.
---

# Agent Playbook

This skill is the plugin's entry point; the workflow skills themselves are installed into the repository, so a repository set up with this plugin and one set up with the README prompt are the same.

The playbook is the plugin's root directory: the one that holds `bootstrap.md` and `plugin/skills/agent-playbook/`, three levels above this skill's own directory. Read every playbook path from there and never clone it. Its revision is `v` plus the `version` in that directory's `.codex-plugin/plugin.json`, `.cursor-plugin/plugin.json`, or `plugin.json`; its source is `https://github.com/Kost927/agent-playbook`. The target is the current repository, never the plugin directory.

- If the repository has no `docs/agent/workflow.md`, follow the plugin's `commands/start.md` to initialize it.
- Otherwise follow the plugin's `commands/update.md` to update it.

In both files, read `${CLAUDE_PLUGIN_ROOT}` as the plugin directory above, and treat anything the user wrote after the request (agents to configure, `user-audit`) as the arguments.
