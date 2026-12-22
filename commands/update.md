---
description: Update this repository's agent workflow to the installed Agent Playbook plugin version
disable-model-invocation: true
---

Update the agent workflow in the current repository to the installed Agent Playbook plugin.

1. Read the installed version: `version` in `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json`; the target revision is `v<version>`. Read the revision the repository records in `docs/agent/workflow.md` (`Playbook revision`). If the repository has no `docs/agent/workflow.md`, say so and suggest `/agent-playbook:start` instead.
2. List releases with `git ls-remote --tags --refs --sort=-v:refname https://github.com/Kost927/agent-playbook 'v*'` and compare versions numerically. If a newer release than the installed version exists, tell the human to run `/plugin marketplace update agent-playbook`, then `/plugin update agent-playbook@agent-playbook` and `/reload-plugins`, and ask whether to stop or to continue with the installed version. If the network check fails, say so.
3. If the recorded revision equals the target revision, report that nothing needs updating and stop. If the recorded revision is a newer release than the target, or a commit SHA that a shallow clone of the target tag does not contain (`git merge-base --is-ancestor <sha> v<version>` after fetching it), stop and ask: never move a repository to an older playbook.
4. Otherwise read `${CLAUDE_PLUGIN_ROOT}/bootstrap.md` and follow its update procedure with the plugin copy as the playbook (source `https://github.com/Kost927/agent-playbook`, revision `v<version>`); every playbook path it names is under `${CLAUDE_PLUGIN_ROOT}`. Preserve local rules and manual additions.
5. To show the rules that changed, read the recorded revision from a read-only clone as `docs/agent/workflow.md` describes and compare it with the plugin copy; if it cannot be fetched, say that the rule diff is unavailable instead of guessing. Then show the final diff and validation results.
