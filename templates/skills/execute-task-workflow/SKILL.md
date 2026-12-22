---
name: execute-task-workflow
description: Plan and implement a repository task using its initialized Agent Playbook workflow. Use for feature, fix, refactor, migration, infrastructure, documentation, or other implementation work that should follow local route selection, acceptance criteria, tests, and capability workstreams.
---

# Execute Task Workflow

<!-- agent-playbook:stop-rules:start -->
> **Stop rules** — these apply before anything else in this file; skip a line that does not concern your role:
> - Send the checkpoint summary as its own message, then ask. Approval is a quoted human reply; silence or an unanswered question never is.
> - On Standard/Full, write no implementation code before its tests commit; commit only when the owner's rules allow it.
> - Start no service, container, virtual machine, or desktop application, and pull no image, beyond the project map's start and verified test commands without explicit approval.
> - On Standard/Full, push only the reviewed commit, plus later commits that change only the task's own records (card, review report, handoff, acceptance Results); anything else added after review gets a short review or the owner's explicit acceptance first.
> - When you hand over a squash message or pull request text, give it in full in the chat, never as a file path.
<!-- agent-playbook:stop-rules:end -->

Use the target repository's initialized workflow rather than a generic language- or framework-specific process.

## Load local context

1. Read applicable repository instruction files.
2. Read `docs/agent/workflow.md`, `docs/agent/project-map.md`, and `docs/agent/capability-map.md` when present.
   On Direct or Fast, the workflow's *Direct and Fast tasks* section and its safety rules are enough: follow them and skip the Standard/Full lines below.
3. Read `docs/agent/integrations.md` when present and respect its primary workflow owner and canonical artifact mapping.
4. If the repository is not initialized, stop task implementation and recommend `initialize-agent-workflow`.

## Perform the task

- Preserve the original request as primary evidence.
- Manage context and subagents per *Context and models* in `docs/agent/workflow.md`: start from artifacts on disk and, on Standard/Full, start a fresh session after the checkpoint and before review.
- Identify affected units, downstream consumers, and capability workstreams.
- Select Direct, Fast, Standard, or Full according to the local workflow and actual risk. On every route, state the route and why for every task, also a follow-up in the same session: before the first edit on Direct/Fast, in the checkpoint on Standard/Full. Escalate when discovery increases risk or the scope grows. After approval, create the task branch, record its base in the card, and commit the specification and card before the tests. A small change whose route comes only from a risk zone may use the light variant from *Route policy* only after the owner approves it at the checkpoint.
- Write design artifacts before the checkpoint when triggered: `ux-flow.md` when a human-facing interaction changes on Standard/Full; `architecture.md` on Full, or on Standard when a new module or unit is added or unit boundaries change (under an approved light variant, a short section of the specification instead). On Full, record the security and mutation-testing gaps.
- Use the canonical specification and task artifacts owned by the recorded integration. When none exists, use the playbook's `templates/specification.md` and `templates/task.md`, with the folder and file names from *Task process* in `docs/agent/workflow.md`.
- Ask questions per *Questions and checkpoints* in `docs/agent/workflow.md`; on Standard/Full, send the checkpoint summary (with `Human-facing change: yes — <UX flow path>` or `no — <reason>`, copied to the task card) as its own message, then ask its open questions as *How to ask* describes, with the approval question in a later call than the questions it depends on, and wait for approval before code.
- Follow *Safety on every route* in `docs/agent/workflow.md` on every route: no push, merge, deploying tag, force-push, or auto-merge into what deploys without explicit approval for that specific action after review (a general "do it" does not count); skip a git hook (`--no-verify`) only when the approval request said so; do not start a service, container, virtual machine, or desktop application, or pull an image, beyond the project map's start and verified test commands without the human's explicit approval, and stop and remove what you started; never ask for secrets in the chat.
- Derive verification from acceptance criteria. Do not delete, skip, loosen, or rewrite agreed tests merely to obtain a pass.
- On Standard/Full, keep this order from *Task process* in `docs/agent/workflow.md`: (1) after approval, a different context writes the tests (none with no test runner) and, when a human-facing interaction changes or there is no test runner, the Plan of `acceptance.md`; their commits come before implementation, and the task card records `Tests commit` and `Acceptance plan commit` (the plan commit carries `Acceptance plan hash` in its message when task artifacts are not committed); no implementation code is written before the playbook's `scripts/check-task.sh --before-code` passes on the card; (2) implementation commit; (3) when a Plan exists, the acceptance tester runs it in a fresh context and fills Results; (4) acceptance finishes before review starts, and the fresh-context review gets those Results; (5) prepare the whole pull request text, squash commit message included, from the playbook's `templates/pr-body.md` as `pull-request.md` in the task folder, describing the change in words. An acceptance criterion or check that cannot run is reported as `not run` with the reason and needs the owner's acceptance; the steps themselves are not skipped.
- Implement the smallest coherent change using verified repository commands and established examples. Check scope per *Task process* in `docs/agent/workflow.md`: targeted checks on the changed files between commits (lint and format only on a tests commit); the full checks (the project map's Full checks line) pass once on the exact commit that is pushed or handed over; a pre-push hook counts for what it runs, and any full check not run on that commit is reported as `not run`.
- The commit order does not grant permission to commit: when local or owner rules require approval before a commit, ask before each one, including tests and plan commits. A subagent that cannot ask leaves its changes uncommitted.
- Ask to push and to open the pull request in one question, as under *Run next* below (GitLab: `git push -o merge_request.create …`; GitHub: `gh pr create`; full commands in the playbook's `templates/pr-body.md`). Opening it needs the human's explicit approval; say so when the project map lists deploys on pull request open. Put the squash commit message, and the description unless you open the pull request with it, in full in the chat in the completion report and again when reporting the push. Check the hosting tool before stating a pull request's state.
- Keep the repository's own rules for this skill only under a last `## Local additions` heading; an update replaces the rest.
- Delete the playbook clone once the task no longer needs it (after the pull request description is written).
- Prepare primary artifacts and evidence for a fresh independent review when the route requires it.

Do not install tools, change workflow ownership, or expand product scope as part of task execution unless the user separately requests it.

## Completion report

End a Direct/Fast task with the short report from *Direct and Fast tasks*. End a Standard/Full task with this block, in the chat, filled in:

````markdown
### What I did
Route: <route>. Reviewed at <sha>; HEAD <sha>.
- <short sha> <commit subject>   (every commit on the branch, in order)

### Review before continuing
- <path> — <what to check there>
- Checks: <full checks on the pushed commit, or `not run — <reason>`>; check-task.sh: <N/N passed, or each FAIL and who settles it>
- Not run or assumed: <criteria, checks, assumptions, residual risks>

### Squash commit message
```text
<the full message: summary in words, then one Task:/AC: pair per task>
```

### Pull request description
<the full description from the playbook's templates/pr-body.md without its Squash section, unless you opened the pull request with it>

### Run next
<one action: "Push `<branch>` and open a pull request into `<base>` titled `<squash message's first line>`?", merge, or answer a named question>
````

Before the block, run the playbook's `scripts/check-task.sh` with `--review`, `--pr pull-request.md`, and `--acceptance` when it exists. Fix every FAIL before asking to push, or show it when only the owner can settle it.
