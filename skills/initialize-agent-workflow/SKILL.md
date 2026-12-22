---
name: initialize-agent-workflow
description: Initialize or update this repository's local agent workflow from the Agent Playbook. Use when asked to set up, bootstrap, refresh, or reconcile AGENTS.md, CLAUDE.md, project maps, capability maps, integrations, and project-local workflow skills, including new, empty repositories (interview and stack decision).
---

# Initialize Agent Workflow

<!-- agent-playbook:stop-rules:start -->
> **Stop rules** — these apply before anything else in this file; skip a line that does not concern your role:
> - Send the checkpoint summary as its own message, then ask. Approval is a quoted human reply; silence or an unanswered question never is.
> - On Standard/Full, write no implementation code before its tests commit; commit only when the owner's rules allow it.
> - Start no service, container, virtual machine, or desktop application, and pull no image, beyond the project map's start and verified test commands without explicit approval.
> - On Standard/Full, push only the reviewed commit: anything added after review gets a short review or the owner's explicit acceptance first.
> - When you hand over a squash message or pull request text, give it in full in the chat, never as a file path.
<!-- agent-playbook:stop-rules:end -->

Initialize the current target repository from the Agent Playbook without changing product code or replacing local policy.

## Source

Use the playbook source and revision supplied by the user. If the target repository already records a source and revision in `docs/agent/workflow.md`, use those for update mode. Otherwise ask for the source only when it cannot be discovered from the invocation context.

When this skill was loaded from an installed agent-playbook plugin (the directory two levels above this `SKILL.md` holds `bootstrap.md` and `.claude-plugin/plugin.json`, `.cursor-plugin/plugin.json`, or `plugin.json`), that directory is the playbook: use the source `https://github.com/Kost927/agent-playbook` and the revision `v<version>` from that manifest, and do not clone.

Read the source playbook's `bootstrap.md` in full and follow it as the authoritative procedure. Read `integrations.md` only when external workflow tooling is detected or requested. Read `greenfield.md` when the repository is greenfield.

## Required outcomes

- Inspect existing repository instructions, worktree changes, architecture boundaries, commands, CI, and representative examples before editing.
- Create or safely reconcile `AGENTS.md`, `CLAUDE.md`, `docs/agent/workflow.md`, `docs/agent/project-map.md`, and `docs/agent/capability-map.md` as directed by `bootstrap.md`.
- Create `docs/agent/integrations.md` only when an integration is active or approved.
- In a greenfield repository, interview the human, then create `docs/agent/product-brief.md`, the stack ADR (default `docs/adr/0001-stack.md`), maps with `planned` entries, and a scaffolding task card as directed by `greenfield.md`.
- Install project-local execution skills for the coding agents already configured in this repository, using the source templates under the playbook's `skills/` directory.
- Preserve manual content and more specific repository rules.
- Record the playbook source and pinned revision.
- Validate paths, commands, links, generated skill metadata, and a no-write second pass.

## Skill installation boundary

Project-local skill files are part of repository initialization. Install skills only for coding agents that are configured: their files are already in the repository, or the user's request names them. Write the canonical copy to `.agents/skills/` (Codex and Cursor both read it; Cursor needs no copy of its own). When Claude Code is configured, also write a byte-identical copy to `.claude/skills/`, the only project path Claude Code reads. Do not use symlinks or other locations.

Do not write to user-global skill directories, install third-party plugins, or run external tool initializers without explicit approval. Do not assume that `AGENTS.md` or `CLAUDE.md` proves a tool is installed; corroborate with repository configuration or the user's request.

Generated skill copies must record the playbook source (URL or local path) and revision in an HTML comment directly after the YAML frontmatter. On update, refresh generated content while preserving manual files outside managed markers. Avoid duplicate skill names across active discovery locations.

## Completion report

Report files created or changed, detected agents and skill destinations, playbook revision, evidence inspected, validations actually run, unresolved facts, and the final diff summary.
