---
name: execute-task-workflow
description: Plan and implement a repository task using its initialized Agent Playbook workflow. Use for feature, fix, refactor, migration, infrastructure, documentation, or other implementation work that should follow local route selection, acceptance criteria, tests, and capability workstreams.
---

# Execute Task Workflow

Use the target repository's initialized workflow rather than a generic language- or framework-specific process.

## Load local context

1. Read applicable repository instruction files.
2. Read `docs/agent/workflow.md`, `docs/agent/project-map.md`, and `docs/agent/capability-map.md` when present.
3. Read `docs/agent/integrations.md` when present and respect its primary workflow owner and canonical artifact mapping.
4. If the repository is not initialized, stop task implementation and recommend `initialize-agent-workflow`; do not fabricate local maps.

## Perform the task

- Preserve the original request as primary evidence.
- Manage context and subagents per *Context and models* in `docs/agent/workflow.md`: start from artifacts on disk and, on Standard/Full, start a fresh session after the checkpoint and before review.
- Identify affected units, downstream consumers, and capability workstreams.
- Select Direct, Fast, Standard, or Full according to the local workflow and actual risk, and state the route and why before the first edit on every route, including whether a changed path is listed under Risk zones in the capability map. Escalate when discovery increases risk or the scope grows. When the route is or becomes Full, write `architecture.md` and record the security and mutation-testing gaps; when a human-facing interaction changes on Standard/Full, write `ux-flow.md` before the checkpoint.
- Use the canonical specification and task artifacts owned by the recorded integration. When none exists, use the repository's local playbook templates.
- Ask questions per *Questions and checkpoints* in `docs/agent/workflow.md`; on Standard/Full, send one checkpoint summary, ask its open questions one at a time ending with the approval question, and wait for approval before code.
- Follow *Safety on every route* in `docs/agent/workflow.md` on every route: no push, merge, deploying tag, force-push, or auto-merge into what deploys without explicit approval for that specific action after review (a general "do it" does not count); never ask for secrets in the chat.
- Derive verification from acceptance criteria. Do not delete, skip, loosen, or rewrite agreed tests merely to obtain a pass.
- On Standard/Full, keep this order from *Task process* in `docs/agent/workflow.md`: (1) after approval, a different context writes the tests (none with no test runner) and, when a human-facing interaction changes or there is no test runner, the Plan of `acceptance.md`; their commits come before implementation and the task card records `Tests commit` and `Acceptance plan commit` (the plan commit carries `Acceptance plan hash` in its message when task artifacts are not committed); (2) implementation commit; (3) when a Plan exists, the acceptance tester runs it in a fresh context and fills Results; (4) the fresh-context review gets those Results, so acceptance runs before review, not after; (5) prepare the pull request description from the playbook's `templates/pr-body.md` and the squash commit message, both describing the change in words; put the squash commit message, and the description unless you open the pull request yourself, in full in the chat, in the completion report and again at push, never only as a file path or with shortened lists. Write no implementation code before its tests commit exists, and send the checkpoint summary before its questions. An acceptance criterion or check that cannot run is reported as `not run` with the reason and needs the owner's acceptance; the steps themselves are not skipped.
- Implement the smallest coherent change using verified repository commands and established examples. Check scope per step 6 of `docs/agent/workflow.md`: targeted checks on the changed files between commits (lint and format only on a tests commit); the full checks (the project map's Full checks line) pass once on the exact commit that is pushed or handed over; a pre-push hook counts for what it runs, and any full check not run on that commit is reported as `not run`. Delete the playbook clone once the task no longer needs it (after the pull request description is written).
- When asking to push, offer to open the pull request in the same step, titled with the squash message's first line (for example `git push -o merge_request.create -o merge_request.target=<branch> -o merge_request.title="<title>"` on GitLab, `gh pr create` on GitHub), and repeat the squash commit message in full when reporting the push. Check the hosting tool before stating a pull request's state.
- Acceptance finishes before review starts. A small change in a risk zone may use the light variant from *Route policy* only after the owner approves it at the checkpoint.
- Do not start a service, container, virtual machine, or desktop application, or pull an image, beyond the project map's start and verified test commands without the human's explicit approval; stop and remove what you started.
- The commit order does not grant permission to commit: when local or owner rules require approval before a commit, ask before each one, including tests and plan commits. A subagent that cannot ask leaves its changes uncommitted.
- Distinguish executed checks from conclusions based on code reading.
- Prepare primary artifacts and evidence for a fresh independent review when the route requires it.

Do not install tools, change workflow ownership, or expand product scope as part of task execution unless the user separately requests it.

## Completion report

Report the selected route, the squash commit message in full, the pull request description unless you opened the pull request yourself, affected workstreams, acceptance-criteria status, changed files, commands and results, checks not run, assumptions, residual risks, and the next workflow action.
