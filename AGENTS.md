# Agent Instructions for the Playbook Repository

This repository is the Agent Playbook itself, not a target repository.

- Validate every change with `bash scripts/validate.sh`. Its phrase checks prove only that a rule's words are present, not that the sentence still means the same: read the diff of every rule change.
- `examples/` holds target-repository fixtures. Their `AGENTS.md`, `CLAUDE.md`, and `docs/agent/` files describe the example project and apply only to work on that example's code. They do not govern changes to the playbook.
- When you change a template, regenerate the affected example files so `scripts/check-target.sh` still passes on both examples.
- Each example records the release tag it was generated against, `v<version>` of the plugin manifests; set it in the version bump. `scripts/validate.sh` checks it.
- Design documents, plans, and status notes are local working files in `docs/superpowers/`, ignored by git. Do not commit them.
- The repository is also a Claude Code and Codex plugin. A release sets the same version in `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, `.cursor-plugin/plugin.json`, the README update prompt, and both examples' `Playbook revision`, then tags `v<version>`. Installed plugins copy the default branch, so every merge to the default branch is a release: bump the version and push the tag with it (`git push --atomic origin main v<version>`; CI on `main` fails without the tag), never content without a version bump; `scripts/validate.sh` fails when they disagree and runs `claude plugin validate` when the `claude` CLI is available.
- Do not add a root `plugin.json`, `commands/`, or `skills/`: Codex and Cursor read a root `plugin.json` or `commands/` before or next to their own manifests, and Claude Code always scans a root `skills/`, so the plugin would lose its entry skill, gain broken commands, or ship the workflow skills twice. Entry points live in `plugin/`.
- The stop rules block at the top of every skill and role comes from `templates/stop-rules.md`. Edit it there and run `python3 scripts/sync-stop-rules.py`; `scripts/validate.sh` fails when a copy differs.
- `evals/run.sh` runs behavior evals with the `claude` CLI; they cost tokens and are not part of `scripts/validate.sh`, which tests only the runner, with a stub `claude`. Run them before a release that changes rules, and add a scenario under `evals/scenarios/` when a trial shows a new repeated failure.
