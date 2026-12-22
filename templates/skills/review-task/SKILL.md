---
name: review-task
description: Independently review a change against its original request, canonical specification, acceptance criteria, contracts, capability workstreams, and repository conventions. Use for fresh-context code review, acceptance review, or pre-ship verification; do not modify code on the first pass unless explicitly asked.
---

# Review Task

<!-- agent-playbook:stop-rules:start -->
> **Stop rules** — these apply before anything else in this file; skip a line that does not concern your role:
> - Send the checkpoint summary as its own message, then ask. Approval is a quoted human reply; silence or an unanswered question never is.
> - On Standard/Full, write no implementation code before its tests commit; commit only when the owner's rules allow it.
> - Start no service, container, virtual machine, or desktop application, and pull no image, beyond the project map's start and verified test commands without explicit approval.
> - On Standard/Full, push only the reviewed commit, plus later commits that change only the task's own records (card, review report, handoff, acceptance Results); anything else added after review gets a short review or the owner's explicit acceptance first.
> - When you hand over a squash message or pull request text, give it in full in the chat, never as a file path.
<!-- agent-playbook:stop-rules:end -->

Review from primary artifacts rather than the implementer's confidence or summary.

## Load review evidence

1. Read applicable repository instructions. Work in a fresh context and record the reviewer and implementer tool/model, per *Context and models* in `docs/agent/workflow.md`.
2. Read `docs/agent/workflow.md`, `docs/agent/project-map.md`, `docs/agent/capability-map.md`, and `docs/agent/integrations.md` when present.
3. Locate the original request, canonical specification, acceptance criteria, contracts/ADRs, task state, complete diff, and relevant surrounding code.
4. If primary requirements are unavailable, state the limitation and do not infer intended behavior solely from the implementation.

## Review

- Confirm affected units, downstream consumers, active capability workstreams, and review scope. Compare the card's `Human-facing change` line with the diff; a missing artifact whose trigger applies (UX flow, acceptance plan, architecture) is blocking.
- Build an acceptance-criteria coverage table before style commentary.
- For a task split into phases on one branch and pull request, the final review before merge, after the last phase, covers the whole branch diff from its base and every phase's criteria, not only the last phase. Phase reviews run targeted checks and the phase's related tests; the full checks and the clean checkout belong to that final review.
- For every criterion, locate implementation evidence and an observable test or other verification.
- Inspect established repository examples and behavior outside the diff where relevant.
- Check failures, recovery, compatibility, state, concurrency, security, delivery, and interaction behavior required by the active workstreams.
- When the task has `acceptance.md`, confirm the Plan section was committed before implementation and is unchanged since the latest acceptance plan commit (or, when task artifacts are not committed, matches the `Acceptance plan hash` in the latest acceptance plan commit message: re-run the hash command from the playbook's `templates/acceptance.md`; a mismatch, the empty-input hash, or no hash commit before the implementation commit is blocking). Confirm acceptance finished before this review, then read its Results: a `fail` is blocking, and a `not run` is blocking unless the owner's quoted acceptance is recorded there (`Owner accepted not run`).
- When the repository has a test runner, detect removed, skipped, weakened, tautological, or implementation-mirroring tests. Run the playbook's `scripts/check-tests-diff.sh --repo <target> --tests-commit <sha> <base>` (tests commit from the task card) from a read-only clone of the playbook at the pinned revision, fetched as `docs/agent/workflow.md` describes; if it cannot be fetched, ask the human before recording `not run` (in a run with no human to ask, record it and flag it). Explain every reported item under Test integrity. The script cannot see an assertion weakened in place or a test inside a block comment, so also read the test diff from the tests commit to the head.
- Run proportionate verified checks when available, including security commands from the project map, and record exact results. On Full routes, unless the specification records an approved light variant, run them from a clean checkout outside the repository directory, removed afterwards; that run counts as the full checks (the project map's Full checks line) on the reviewed commit.
- Give every material finding a concrete trigger, expected and actual behavior, impact, precise location, and related criterion or invariant.
- Separate blocking findings, non-blocking improvements, unverified scenarios, and residual risk.
- When asked to look at commits added after review (fixes, follow-ups), review their diff against the findings and criteria before push and add a new `Reviewed commit: <sha>` line to the report, since `check-task.sh` reads the latest one; commits that get no such review are pushed only after the owner accepts that.

Keep the first pass diagnostic. Do not modify code unless the user explicitly asks for fixes after reviewing the findings.

## Output

Use the repository's canonical review artifact when an integration owns it; otherwise follow the playbook's `templates/review-report.md`. Lead with findings ordered by severity, then acceptance coverage, checks performed, checks not performed, and residual risks. Say explicitly when no material findings are found without claiming unrun scenarios were verified.
