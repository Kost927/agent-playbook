# Agent Workflow

<!-- agent-playbook:start -->
Playbook source: `https://github.com/Kost927/agent-playbook`  
Playbook revision: `086d9114824b333533e40d440b7a333f217869a7`  
Last reconciled: `2026-11-21`  
Update the date only when this file's facts change; the revision always tracks the pinned playbook.

A reference such as "the playbook's `templates/pr-body.md`" means that path in the Playbook source at the Playbook revision above. Read it there from a read-only clone in a temporary directory outside this repository, using the Playbook source and revision above: for a tag, `git clone --depth 1 --branch <revision> <source> <tmp>`; for a commit SHA (the full 40 characters; resolve a short one first), `git init <tmp>`, `git -C <tmp> fetch --depth 1 <source> <sha>`, and `git -C <tmp> checkout FETCH_HEAD`. Run its scripts from that clone with this repository's path as `--repo`, and delete the clone afterwards. Do not copy it into this repository unless asked. If it cannot be fetched, ask the human before recording "not run — playbook unavailable"; in a run with no human to ask, record it and flag it in the report.

## Required reading

1. Read repository and directory-specific instruction files.
2. Read [`project-map.md`](project-map.md) for verified commands, architecture, and examples.
3. Read [`capability-map.md`](capability-map.md) and activate every workstream affected by the task.
4. If `integrations.md` exists beside this file, use its primary workflow owner and canonical artifact mapping; do not run overlapping methodologies.

## Task process

1. Inspect the request and relevant code before editing.
2. Identify affected repository boundaries and capability workstreams, then select the Direct, Fast, Standard, or Full route based on risk and reversibility. On every route, state the route and why before the first edit, including whether a path to be changed is listed under Risk zones in [`capability-map.md`](capability-map.md); re-check it when the scope or the set of changed files grows.
3. For Standard and Full routes, record the original request and acceptance criteria with stable IDs under `docs/agent/tasks/` (an active integration may override this path).
4. Ask questions and run checkpoints as described in [Questions and checkpoints](#questions-and-checkpoints) below; on Standard/Full, wait for approval before writing tests or implementation code.
5. Derive tests from acceptance criteria. Do not delete, skip, or weaken agreed tests. On Standard/Full, commit the tests (plus minimal stubs, no behavior) before implementation and record `Tests commit: <sha>` in the task card; the implementer escalates a wrong test instead of editing it, and a fix lands in a new tests-only commit added to that list. Before review, run the playbook's `scripts/check-tests-diff.sh --repo <target> --tests-commit <latest sha> <base>` from the clone described above; it is a heuristic, so the reviewer also reads the test diff and explains every reported item. On Standard/Full, whenever the acceptance tester will run, the test author also commits the Plan section of the task's `acceptance.md` (the playbook's `templates/acceptance.md`) before implementation, recorded as `Acceptance plan commit: <sha>` and read-only afterwards. When task artifacts are not committed (task folders ignored by git), the acceptance plan commit is the commit whose message carries `Acceptance plan hash: <hash>`, computed in the task folder with `tr -d '\r' < acceptance.md | sed -n '/^## Plan *$/,/^## Results *$/p' | git hash-object --stdin`: the tests commit, or an empty commit (`git commit --allow-empty`) when there is no test runner or for a plan fix. The file needs both `## Plan` and `## Results` headings; the empty-input hash `e69de29bb2d1d6434b8b29ae775ad8c2e48c5391` is invalid. The tester and the reviewer re-run the command, and a hash that differs from the latest recorded one is blocking (reformatting the Plan also changes it). With no test runner (test command `none configured`), propose adding one as a separate decision at the checkpoint; until then that plan commit replaces the tests commit. Do not write implementation code before the tests commit exists for the criteria it covers, and never commit tests while an uncommitted implementation sits in the working tree (a hook would pass them against it); a plan fix that adds or changes criteria is committed before their implementation. If a git hook rejects the tests commit because the new tests fail, follow the decision in Local additions below, or ask the owner when there is none; never skip or weaken tests, or bypass hooks, to get past it without that decision.
6. Implement a scoped change using repository conventions and verified commands. Check scope: before each intermediate commit run targeted checks on the changed files (the project map's targeted checks: lint, format, related tests; a pre-commit hook that runs them counts). On a tests commit the new tests are expected to fail, so run only lint and format. Do not run the full checks on intermediate commits. The full checks are the commands on the project map's Full checks line (without it, every verified lint, static analysis, test, and build command, including repository-wide lint). They must pass once on the exact commit that is pushed or handed to the human: a reviewer's clean-checkout run on that commit counts, and so does a pre-push hook for the commands it runs, but only once it has run on that commit; run the rest by hand and do not repeat them for the pull request. When the hook reruns checks a reviewer already ran on that commit, accept it without bypassing it or adding a manual run. After review fixes, run them again on the new final commit, or, when the owner allows it, rely on targeted checks plus CI and say so in the report. Report each full check that did not run on that commit as `not run` with the reason. When the project map has no targeted checks row, propose one at the checkpoint and until then lint and format only the changed files with the verified lint and format tools. Local additions and owner rules take precedence.
7. Report commands actually run, results, unrun checks, assumptions, and remaining risks.
8. For meaningful changes, use a fresh-context reviewer with the original request, acceptance criteria, contracts, diff, and repository access. On Full the reviewer runs checks from a clean checkout (fresh clone or worktree outside the repository directory, clean install, removed after the review, so repository-wide commands never scan it); on Standard it is recommended. Before review on Standard/Full, when a human-facing interaction changed or there is no test runner, run the playbook's `roles/acceptance-tester.md` in a fresh context against the running software (never production or real payments; nothing installed) and give its `acceptance.md` Results to the reviewer. A `fail` is blocking; a `not run` needs explicit owner acceptance. When a human-facing interaction changes after the acceptance run, re-run the affected Plan steps before review, or before push when the change comes after review. Commits added after review (fixes, follow-ups) get a short fresh-context review of their diff before push; push them unreviewed only after the owner accepts that in the chat.
9. Open pull requests with the playbook's `templates/pr-body.md` (on Direct/Fast, Test integrity and Security checks may be `n/a — Direct/Fast`). For Standard/Full: make sure the full checks passed on the commit being pushed (step 6) and run the project map's security commands, exercise criteria in staging or preview when one exists, run DAST only for Full with a web surface and staging, update the changelog only if the repository keeps one, and never install scanners as part of a task. If a Full-route change has no security commands to run, record the gap as a risk and propose adding them as a separate decision.

## Route policy

- **Direct:** mechanical and behavior-preserving.
- **Fast:** small, familiar behavior with limited blast radius.
- **Standard:** user-visible or multi-module behavior and meaningful regression risk.
- **Full:** contracts, authorization, payments, migrations, sensitive data, difficult rollback, or high operational risk.

Size gives a starting default: one task in one unit with no behavior change → Direct, or a small familiar change → Fast; 2–5 tasks, several units, one new module or API, or a compatible internal contract change → Standard; more than 5 tasks, several teams, several new modules, or a public or breaking contract → Full. Risk always overrides size: authorization, payments, sensitive data, or difficult rollback → Full. Any migration → at least Standard; one that changes existing production data → Full. A task that changes a path listed under Risk zones in [`capability-map.md`](capability-map.md) starts at that zone's minimum route; a heavier route from other signals still wins. If size and risk disagree, take the heavier route. With uncertain size, take the lighter route and escalate on evidence; with uncertain risk, or both, take the heavier one.

A task should fit one focused implementation session and a reviewable diff (about 500 changed lines, excluding generated files and lockfiles); split larger ones or record why not. When the owner keeps a larger task in one ticket, branch, and pull request split into phases, each phase is a task with its own checkpoint, handoff, commits, and review as its route requires, and a final fresh-context review of the whole branch diff from its base runs before merge. When review starts, a task has one implementation commit, after the tests commit on Standard/Full; refactoring and review fixes are follow-up commits for the same task or are squashed. When a task card exists, commit messages carry `Task: <id>` and `AC: <ids>` lines. This commit sequence sets the order; it does not grant permission to commit: when local or owner rules require approval before a commit, ask before each one, including tests and plan commits; a subagent that cannot ask leaves its changes uncommitted, and the session that talks to the human asks and commits. Prepare the pull request description from the playbook's `templates/pr-body.md`, describing the change and each criterion in words, not only by ID; put the proposed squash commit message, and the description unless you open the pull request yourself, in full in the chat, in the completion report and again when the branch is pushed, never only as a path to a task file and never with shortened lists. The squash commit message is a summary of the change in words plus one `Task:` and `AC:` pair for each task on the branch, without the `Acceptance plan hash` line; it replaces the tool's default (often the first commit's message, the tests commit, or a pull request title taken from it). Propose a pull request title equal to the squash message's first line and remind the human to paste the squash block into the merge dialog. Before saying whether a pull request exists or was merged, check the hosting tool (its CLI or API) or say that it was not checked.

Design artifacts go in the task folder only when triggered, and are written before the checkpoint: the playbook's `templates/ux-flow.md` on Standard/Full when a human-facing interaction (screen or CLI) changes; the playbook's `templates/architecture.md` on Full, or on Standard when a new module or unit is added or boundaries change. Mutation testing runs on Full for critical domain logic (wrong money, data, or authorization outcomes) when the project map lists a tool; otherwise record the gap, propose adding one as a separate decision, and never install it as part of a task. Reuse the capability map's design system; never invent one.

Escalate the route when new evidence increases risk. Local repository requirements always apply.

## Questions and checkpoints

- Ask only when two reasonable implementations behave differently, a product/security/data-loss/irreversible decision is needed, the request conflicts with code, tests, or instructions, or the route rises mid-task.
- Do not ask what code, documentation, or the project map answers: look first, and ask only if they do not. Make process choices yourself and mention them.
- Ask one decision at a time. With a structured question tool (for example `AskUserQuestion` in Claude Code), use it: a line of context, 2–4 options, the recommended one first and marked `(Recommended)`, and free text for the human's own answer; up to four independent questions per call, dependent ones in a later call. Without one, one question per message with options `a)`, `b)`, `c)` and "or write your own answer". Skip questions an earlier answer made moot.
- **Direct/Fast:** state the route and why before the first edit (see Task process step 2), then proceed and list assumptions in the final report.
- **Standard/Full checkpoint:** after recording acceptance criteria and before writing tests or implementation code, send one summary with route and reason (including any Risk zones match), affected units and workstreams, acceptance criteria, assumptions, and, when triggered, the UX flow and architecture summary; then ask its open questions one at a time, end with the approval question, and wait for approval. The checkpoint summary comes before its questions, never after them: send it as its own message, then ask. Approval covers only what was shown: if scope, acceptance criteria, or affected units change, send a new checkpoint.
- **Escalation mid-task:** if a Direct/Fast task needs Standard/Full, stop editing and send a checkpoint that lists the work already done before any further code.
- Record answers and decisions in the canonical specification, and unconfirmed assumptions in its Assumptions section.
- A Standard/Full checkpoint with no questions and no assumptions is a warning sign: re-read the request; if there truly are none, write "No open questions, because …". Do not invent questions to avoid it.
- **Standard/Full specifications** have goals and user stories; every user story has at least one criterion, each criterion names its story and type (`happy`, `error`, `edge`, `authorization`, `invariant`, `compatibility`), `happy` and `error` are required, and other types are covered or marked `n/a: <reason>`.

## Safety on every route

- Deploys: never push to or merge into a branch that deploys (project map), push a deploying tag or release, force-push a shared branch, enable auto-merge, or merge a pull request without the human's explicit approval for that specific action after review; a general "do it" or an earlier approval does not count. If the project map does not list deploy triggers, treat the default, `main`, `master`, `production`, `prod`, and `release/*` branches as deploying.
- Secrets: never ask for passwords, tokens, or other secrets in the chat; use the environment variables or secret store the project map names, and if none exist ask the human to set one up and mark the step `not run`. A pasted secret is used only in the session, never written to files, commits, logs, or task artifacts; suggest rotating it.

## Context and models

- Start each stage from artifacts on disk, not from conversation memory. Read only the files the task names; send long output to files. If you are building on an assumption the artifacts do not support, stop and return to the artifacts.
- **Standard/Full:** start a fresh session after the approved checkpoint and again before review. Before each reset, record the approval and decisions in the specification and write a handoff under `docs/agent/tasks/`; the next session starts from that handoff. A subagent briefed only from that handoff counts as a fresh session when the parent does not do that stage itself; continuing in the same conversation does not.
- Use subagents for context isolation with self-contained briefs: exploration returns conclusions, critique and devil's advocate see only artifacts, and the reviewer sees artifacts and the diff, never the implementer's narrative. On Standard/Full, tests come from a different context than the implementation.
- Review Standard/Full changes on a different model family than the implementation when available; otherwise another model or a fresh session. Record both in the review report.
- Use the model roster below for each role; never guess model names.

## Validation

Use only commands verified in the project map. Distinguish executed checks from conclusions based on code reading. Never claim a scenario was verified when it was not run.
<!-- agent-playbook:end -->

## Model roster

Owned by this repository; playbook updates keep it. Onboarding may add the `Independent review` row and fill roster rows that are missing, `unknown — asked, not answered`, or `session default` when the owner asks, only from the owner's answers; it never changes another recorded model. Use `session default` when no model is chosen; mark owner answers `(owner, <YYYY-MM-DD>)`.

| Role | Tier | Model |
| --- | --- | --- |
| Specification critique, architecture, review | deep | `session default` (owner, 2026-11-21) |
| Implementation, test authoring | standard | `session default` (owner, 2026-11-21) |
| Search, summaries, mechanical edits | fast | `session default` (owner, 2026-11-21) |
| Independent review | — | Claude Code, fresh session (owner, 2026-11-21) |

## Local additions

Content below this heading is maintained by the project team and must survive playbook updates.
