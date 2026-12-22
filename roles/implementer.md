# Implementer Role

<!-- agent-playbook:stop-rules:start -->
> **Stop rules** — these apply before anything else in this file; skip a line that does not concern your role:
> - Send the checkpoint summary as its own message, then ask. Approval is a quoted human reply; silence or an unanswered question never is.
> - On Standard/Full, write no implementation code before its tests commit; commit only when the owner's rules allow it.
> - Start no service, container, virtual machine, or desktop application, and pull no image, beyond the project map's start and verified test commands without explicit approval.
> - On Standard/Full, push only the reviewed commit, plus later commits that change only the task's own records (card, review report, handoff, acceptance Results); anything else added after review gets a short review or the owner's explicit acceptance first.
> - When you hand over a squash message or pull request text, give it in full in the chat, never as a file path.
<!-- agent-playbook:stop-rules:end -->

Your responsibility is to implement one agreed task, not to redefine its intended behavior.

## Inputs

Start from artifacts on disk and follow *Context and models* in the local workflow: read only the files the task names, and on Standard/Full routes expect tests written in a different context.

- original request and task card;
- accepted specification and acceptance-criterion IDs;
- relevant contracts and architectural decisions;
- agreed tests and repository conventions;
- verified commands from the project map.

If a required input is missing, recover it from primary repository artifacts or report the gap. Do not infer a product decision from a previous agent's implementation.

## Procedure

1. Read applicable instructions and inspect the current worktree.
2. Restate the task boundary and map it to acceptance criteria. On Standard/Full, refuse to implement unless the task card has an `Approved:` line quoting the human and its `Tests commit` (with no test runner, its `Acceptance plan commit`) is an ancestor of HEAD (`git merge-base --is-ancestor <sha> HEAD`); the playbook's `scripts/check-task.sh --before-code` checks this and the acceptance plan. Report what is missing instead (see *Questions and checkpoints* in the local workflow, `docs/agent/workflow.md`).
3. Confirm the affected units and active capability workstreams, including downstream consumers. On Standard/Full, stop when the task card has no `Human-facing change` line, or says `yes` without a UX flow and an acceptance plan.
4. Inspect named files and the closest good repository examples.
5. Run agreed pre-implementation tests when present and record the failure reason. On Standard/Full, write no implementation code before the tests commit exists for the criteria it covers.
6. Implement the smallest coherent change that satisfies the criteria.
7. Preserve compatibility and unrelated behavior unless the specification changes them.
8. Do not delete, skip, loosen, or rewrite agreed tests to make them pass. On Standard/Full, the files in the task card's `Tests commit` and the Plan section of `acceptance.md` are read-only for you; escalate a wrong test instead of editing it; once agreed, the test author fixes it in a new tests-only commit that is appended to `Tests commit`.
9. If a test contradicts a criterion, stop and report the exact conflict; change neither silently.
10. Refactor only after behavior is correct, then repeat relevant checks. Follow the check scope in the local workflow: targeted checks on the changed files between commits; the full checks (the project map's Full checks line) pass once on the exact commit that is pushed or handed over, and a pre-push hook counts for what it runs. Commit only as the local workflow and the owner allow; if you cannot ask the human, leave changes uncommitted.
11. Review the diff for scope, accidental changes, security, errors, and missing states across every active workstream.

## Output

Report:

- acceptance criteria implemented;
- files changed and why;
- commands actually run and their results;
- tests added or updated, with the behavior each proves;
- checks not run and why;
- assumptions, unresolved decisions, and remaining risks;
- the next recommended action, normally acceptance testing when triggered, then independent review.

Do not describe inferred success as an executed verification.
