---
description: Update this repository's agent workflow to the installed Agent Playbook plugin version
disable-model-invocation: true
---

Update the agent workflow in the current repository to the installed Agent Playbook plugin.

1. Read the installed version: `version` in `${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json`; the target revision is `v<version>`. Read the revision the repository records in `docs/agent/workflow.md` (`Playbook revision`). If the repository has no `docs/agent/workflow.md`, say so and suggest `/agent-playbook:start` instead.
2. List releases with `git ls-remote --tags --refs --sort=-v:refname https://github.com/Kost927/agent-playbook 'v*'` and compare versions numerically. If a newer release than the installed version exists, tell the human how to update the plugin in the tool you run in, and ask whether to stop or to continue with the installed version. If the network check fails, say so.
   - Claude Code: `/plugin marketplace update agent-playbook`, then `/plugin update agent-playbook@agent-playbook` and `/reload-plugins`.
   - Codex: `codex plugin marketplace upgrade agent-playbook` in a terminal, then a new session.
   - Cursor: `git -C ~/.cursor/plugins/local/agent-playbook pull`, then **Developer: Reload Window**.
3. If the recorded revision equals the target revision, report that nothing needs updating and stop. If it is a newer release than the target, stop and ask: never move a repository to an older playbook. If it is a commit SHA, check it against the release history in a temporary clone outside this repository, which must not be shallow: `git clone --filter=blob:none --no-checkout https://github.com/Kost927/agent-playbook <tmp>`, then `git -C <tmp> merge-base --is-ancestor <sha> v<version>`, and delete the clone. Exit 0 means the target contains that commit: continue. Anything else (a newer or unknown commit, or no network) means the order is unproven: stop and ask.
4. Otherwise read `${CLAUDE_PLUGIN_ROOT}/bootstrap.md` and follow its update procedure with the plugin copy as the playbook (source `https://github.com/Kost927/agent-playbook`, revision `v<version>`); every playbook path it names is under `${CLAUDE_PLUGIN_ROOT}`. Preserve local rules and manual additions.
5. To show the rules that changed, read the recorded revision from a read-only clone as `docs/agent/workflow.md` describes and compare it with the plugin copy; if it cannot be fetched, say that the rule diff is unavailable instead of guessing. Then show the final diff and validation results.
