# Agent Instructions for the Playbook Repository

This repository is the Agent Playbook itself, not a target repository.

- Validate every change with `bash scripts/validate.sh`.
- `examples/` holds target-repository fixtures. Their `AGENTS.md`, `CLAUDE.md`, and `docs/agent/` files describe the example project and apply only to work on that example's code. They do not govern changes to the playbook.
- When you change a template, regenerate the affected example files so `scripts/check-target.sh` still passes on both examples.
- The playbook revision recorded in an example is the commit it was first generated from. A commit cannot record its own hash, so after regeneration that field can lag behind the content; treat the template as the source of truth.
- Design documents, plans, and status notes are local working files in `docs/superpowers/`, ignored by git. Do not commit them.
- The repository is also a Claude Code and Codex plugin. A release sets the same version in `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, `.cursor-plugin/plugin.json`, `plugin.json`, and the README update prompt, then tags `v<version>`. Installed plugins copy the default branch, so every merge to the default branch is a release: bump the version and push the tag with it, never content without a version bump; `scripts/validate.sh` fails when they disagree and runs `claude plugin validate` when the `claude` CLI is available.
- The stop rules block at the top of every skill and role comes from `templates/stop-rules.md`. Edit it there and run `python3 scripts/sync-stop-rules.py`; `scripts/validate.sh` fails when a copy differs.
- `evals/run.sh` runs behavior evals with the `claude` CLI; they cost tokens and are not part of `scripts/validate.sh`. Run them before a release that changes rules, and add a scenario under `evals/scenarios/` when a trial shows a new repeated failure.
