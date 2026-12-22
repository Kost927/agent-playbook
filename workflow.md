# Shared Task Workflow

Use this workflow after a target repository has been initialized. Local repository instructions and verified project facts override examples in this document.

## Choose a route

Select process depth from impact and reversibility. Size signals give a starting default; line count alone never decides.

| Route | Use when | Required artifacts and checks |
| --- | --- | --- |
| Direct | Mechanical, local, behavior-preserving change with cheap rollback | Clear request, focused diff review, proportionate existing check |
| Fast | Small, familiar behavior using an established pattern, including a small visible change in one unit; limited blast radius | Short acceptance statement, implementation, focused test/check, self-review |
| Standard | Other user-visible behavior, a compatible addition to a published contract, multiple modules, new state/data flow, or meaningful regression risk | Specification with acceptance criteria, task plan, tests derived from criteria, implementation, independent review |
| Full | Public or breaking contract, authorization, payments, migration of existing production data, sensitive data, cross-team dependency, difficult rollback, or high operational risk | Standard route plus UX/architecture/contract review as relevant, ADRs, compatibility and rollout plan, clean-environment validation, post-release monitoring |

Size signals suggest a default route:

| Signal | Direct | Fast | Standard | Full |
| --- | --- | --- | --- | --- |
| Behavior change | none | small and familiar | user-visible or multi-module | contract-level or cross-team |
| Expected tasks or PRs | 1 | 1 | 2–5 | more than 5, or several teams |
| New module or API | none | none | one | several, or a new subsystem |
| Contract change | none | none | internal, compatible | public or breaking |
| Affected units | one | one | several | several with deployment ordering |

Risk always overrides size: authorization, payments, sensitive data, or difficult rollback mean Full even for a small diff. Any migration means at least Standard; a migration that changes existing production data (backfill, rename, drop, a new required column) means Full. A task that changes a path listed under Risk zones in the capability map starts at that zone's minimum route; a heavier route from other signals still wins. A small change in a risk zone (about 100 changed non-test lines or fewer, in one unit, with no contract, migration, or data change) keeps the zone's route, but when the zone's minimum is the only reason for the route, the checkpoint may propose a light variant, which applies only after the owner approves it and the specification records that approval: the review runs without a clean checkout, architecture is a short section of the specification instead of a separate file, and when CI runs the repository-wide lint, lint on the changed files replaces it locally. Tests first, acceptance when triggered, the fresh-context review, the other full checks on the pushed commit, and the security commands stay. When size and risk suggest different routes, take the heavier one. When the route is unclear, decide by what is uncertain: with uncertain size, take the lighter route and escalate when evidence appears; with uncertain risk (data, security, contracts), or when both are uncertain, take the heavier one.

Escalate the route whenever new evidence increases risk. An agent may recommend a route, but a human owns product and risk decisions.

## Questions and checkpoints

Ask questions that change what gets built, and nothing else. Every question costs the human attention; every wrong guess costs rework.

### When to ask

Stop and ask when:

- two reasonable implementations would behave observably differently;
- a product, security, data-loss, or irreversible decision is needed;
- the request conflicts with code, tests, or repository instructions;
- discovery raises the route mid-task (for example Fast becomes Standard).

### When not to ask

- The code, documentation, or project map can answer it: look first, and ask only if they do not.
- It is a process choice the agent owns, such as file names or test layout that follow existing conventions. Make the choice and mention it in the report.

### How to ask

Keep each question to one decision, so the human never has to read a long list of questions at once.

- When the agent has a structured question tool (for example `AskUserQuestion` in Claude Code), use it for every question: one line of context (what was found and what the answer changes), 2–4 concrete options with their trade-offs, the recommended option first and marked `(Recommended)`, and the tool's free-text choice for the human's own answer. Up to four independent questions may share one call; a question that depends on another's answer goes in a later call. The approval question goes in a later call than the questions it depends on. Open interview questions (for example in greenfield) may have no options and rely on the free-text answer.
- Without such a tool, ask one question per message: a line of context (what was found and what the answer changes), options as `a)`, `b)`, `c)` with the recommendation first, and "or write your own answer"; then stop and wait for the reply. Use the conversation and artifact languages recorded in the local workflow's *Languages* section.
- Ask dependent questions in order and skip any that an earlier answer made moot.
- An unanswered question is neither approval nor a choice of the recommended option: ask it again. If the run is non-interactive (including when the structured tool is unavailable or fails for that reason), record the questions as unanswered instead of waiting; on Standard and Full the run then ends at the checkpoint, with no tests or code written.

### Checkpoints by route

- **Direct and Fast:** before the first edit of every task, also a follow-up in the same session, state the route and why in one line, including whether a path to be changed is listed under Risk zones in the capability map (a match sets that zone's minimum route). Re-check it when the scope or the set of changed files grows. Then proceed without stopping unless a "when to ask" condition applies, and list assumptions in the final report.
- **Standard and Full:** after specifying and critiquing the behavior (lifecycle steps 2–3) and before writing tests or implementation code, send one checkpoint summary containing the route and why (including any Risk zones match in the capability map), affected units and workstreams, acceptance criteria, assumptions, `Human-facing change: yes — <UX flow path>` or `no — <reason>` (copied to the task card), and, when triggered, the UX flow and an architecture summary (see step 4). Then ask its open questions as described in [How to ask](#how-to-ask), finishing with the approval question, and wait for approval. The checkpoint summary comes before its questions, never after them: send it as its own message, then ask. Record the approval in the task card as `Approved: <YYYY-MM-DD> "<the human's reply, quoted>"`; without a quoted reply there is no approval.
- Approval covers only what the checkpoint showed. If scope, acceptance criteria, or affected units change afterwards, send a new checkpoint before continuing.
- **Escalation mid-task:** when a Direct or Fast task turns out to need Standard or Full, stop editing, then send a checkpoint that also lists the work already done, before any further code.
- Record answers and decisions in the canonical specification (its Decisions table when using the playbook template), and unconfirmed assumptions in its Assumptions section.
- A Standard or Full checkpoint with no open questions and no assumptions is a warning sign: the request almost always leaves something unstated. Re-read it for unstated decisions; if there truly are none, write "No open questions, because …" with the reason.

## Safety on every route

These rules apply on Direct, Fast, Standard, and Full alike.

- Deploy triggers are listed in the project map. Never push to or merge into a branch that deploys, push a tag or create a release that deploys, force-push a shared branch, enable auto-merge or a merge queue, or merge a pull request (for example with `gh pr merge`) without the human's explicit approval for that specific action, given after the review result is known. A general "do it", an approved checkpoint, or an earlier approval does not count. When the project map says `none found`, `unknown`, or `planned`, treat the default branch and any `main`, `master`, `production`, `prod`, or `release/*` branch as deploying until the human confirms otherwise. Ask before the first push of a task branch, and say so when its deploy triggers are `unknown` or every branch deploys to a shared environment. That approval covers later pushes of reviewed commits to the same branch, never a merge or a deploy.
- Do not start a service, container, virtual machine, or desktop application (for example Docker Desktop, a database server, or an emulator), pull an image, or install anything beyond the project's verified install command without the human's explicit approval for that action. The project map's start command and verified test commands are allowed; this rule covers anything beyond them. Use only services that are already running and that the project map allows; when the check is done, stop and remove what you started.
- Never ask for passwords, tokens, or other secrets in the chat. Use credentials from the environment variables or secret store the project map names; if none exist, ask the human to set one up and mark the dependent step `not run`. If a human pastes a secret anyway, use it only in the running session, never write it to a file, commit, log, or task artifact, and suggest rotating it.

## Context and models

Agent quality degrades as a conversation grows: old details crowd out new ones (context rot), a wrong assumption keeps steering later steps (context poisoning), and facts in the middle of a long context are missed (lost in the middle). Treat context as a resource to manage.

### Context hygiene

- Start every stage from artifacts on disk (request, specification, task card, handoff), not from what the conversation remembers.
- On Standard and Full routes, start a fresh session twice: after the checkpoint is approved, and after implementation before review. Before each reset, record the approval in the task card and any decisions in the specification, and write a handoff under the task artifacts path; the next session (a new session or the tool's context-reset command) starts from that handoff. Running the next stage in a subagent briefed only from that handoff counts as a fresh session, when the parent passes only the handoff and does not do that stage itself; continuing in the same conversation does not.
- Read the files the task card names and the closest examples; do not load whole directories "for context".
- Send long command output to a file and read the part you need.
- Put scripts and other runnable helpers in a scratch directory outside the repository, not in the task folder: repository-wide commands such as lint scan task folders even when git ignores them.
- If you notice you are building on an assumption the artifacts do not support, stop and return to the artifacts instead of patching the conversation.

### Subagents

Use subagents for context isolation first; parallelism is a side benefit.

- Exploration: a subagent searches and returns conclusions with paths, not file dumps.
- Specification critique and devil's advocate: a fresh subagent reads only the artifacts.
- Test authoring: on Standard and Full, tests come from a different context than the implementation (see lifecycle step 6).
- Review: the reviewer gets the original request, the specification, the diff, and repository access, never the implementer's narrative.

Give every subagent a self-contained brief with the paths it must read and the exact output you need.

### Model roles

| Tier | Use for |
| --- | --- |
| deep | specification critique, architecture and contract decisions, devil's advocate, review |
| standard | implementation, test authoring |
| fast | search, summaries, mechanical edits |

The target repository records which concrete model serves each tier in its local workflow. When none is recorded, use the session default and do not guess.

### Independent review across vendors

On Standard and Full routes, run the review on a different model family than the implementation when one is available, for example by implementing with one vendor's coding agent and reviewing with another's. Otherwise use another model or at least a fresh session. The review report states which tool and model implemented and which reviewed.

## Lifecycle

### 1. Discover

- Read the original request and applicable repository instructions.
- Inspect the project map, capability map, relevant code, configuration, tests, and good analogues.
- If `docs/agent/integrations.md` exists, follow its recorded primary workflow owner, artifact mapping, and conflict policy. Do not start a second methodology for the same task.
- Identify every affected unit and downstream consumer, then activate the relevant workstreams from [`profiles/capability-workstreams.md`](profiles/capability-workstreams.md).
- Separate verified facts, assumptions, and decisions that require human input.
- Ask questions according to [Questions and checkpoints](#questions-and-checkpoints).

### 2. Specify behavior

For standard and full routes, use the canonical specification artifact recorded by the active integration. When no integration owns specifications, create one from [`templates/specification.md`](templates/specification.md). State goals with observable success measures and the user stories they serve (`US-1: As a <role>, I want <capability>, so that <outcome>`). Give each acceptance criterion a stable ID such as `AC-1`, the story it serves, and a type, and express observable behavior, including failure, recovery, compatibility, and state transitions as relevant.

- Every user story has at least one criterion.
- Types are `happy`, `error`, `edge` (boundaries, empty states, limits), `authorization`, `invariant`, and `compatibility`. `happy` and `error` are required. The others are required when relevant; otherwise record `<type> — n/a: <reason>` instead of omitting them silently.
- Also consider recovery, accessibility, and operational behavior, and add criteria where they matter.
- Criteria describe behavior in the user's or consumer's terms. Naming the surface (API, CLI, a screen) is fine; paths, status codes, schemas, and queries belong in Contracts and invariants, and criteria reference them. This keeps criteria valid when the implementation changes.
- Name what is observed; "works correctly" is untestable.

Acceptance criteria are the shared contract between the test author, implementer, and reviewer. Preserve the original request alongside them.

### 3. Critique the specification

For material changes, use a fresh context to find contradictions and cases where two reasonable implementations would behave differently. The critique checks at least:

- every user story has a criterion, and every criterion names its story and type;
- the required types are present or recorded as `n/a` with a reason;
- no criterion contains implementation detail that belongs in Contracts and invariants;
- each criterion is specific enough that two teams would not build it differently.

Resolve important ambiguity before implementation. Record unresolved items explicitly. Write any design artifacts that step 4 triggers (UX flow, architecture) before this checkpoint, then run the Standard/Full checkpoint from [Questions and checkpoints](#questions-and-checkpoints). After approval, create a task branch from the up-to-date base unless one exists, record `Base: <branch>` in the task card, and commit the specification, design artifacts, and card before the tests commit; when git ignores task folders, they stay local.

### 4. Design only what risk and active workstreams require

- **Observable interaction:** invocation path, inputs, outcomes, alternatives, failures, recovery, and applicable usability or protocol constraints.
- **Architecture:** unit boundaries, data/control flow, dependency direction, failure handling, and costly-to-reverse decisions.
- **Contracts and state:** schemas, fields, types, optionality, errors, compatibility, concurrency, persistence, migrations, and ordering.
- **Operations and delivery:** build/publication/deployment scope, rollout, rollback, configuration, metrics, alerts, and baseline behavior.
- **Trust:** permissions, untrusted inputs, sensitive data, auditability, and compliance constraints.

Use an ADR based on [`templates/adr.md`](templates/adr.md) for important decisions with plausible alternatives. These design artifacts are required only when their trigger applies, and live in the task folder next to the specification:

| Artifact | Required when |
| --- | --- |
| UX flow from [`templates/ux-flow.md`](templates/ux-flow.md) | Standard or Full route and a human-facing interaction changes; written before tests and shown at the checkpoint |
| Architecture from [`templates/architecture.md`](templates/architecture.md) (C4 context and containers in Mermaid, short arc42-style sections) | Full route, or Standard route that adds a new module or unit or changes boundaries between units; written before the checkpoint |
| Mutation testing | Full route with critical domain logic, and the project map lists a mutation-testing command; otherwise record the gap and propose adding a tool as a separate decision, and never install one as part of a task |

Critical domain logic means code whose silent mistake produces wrong money, data, or authorization outcomes. Record mutation results in the pull request.

When the capability map records a design system, use its existing components and tokens; a new component needs a justification in the specification's Decisions. When it records none, do not invent one.

### 5. Split into independently acceptable tasks

Use the canonical task artifact recorded by the active integration. When no integration owns task state, create task cards from [`templates/task.md`](templates/task.md). Each task should map to acceptance criteria, name its dependencies and relevant files, and have a verification method.

- A task should fit one focused implementation session (about a day of work) and a reviewable diff (about 500 changed lines, excluding generated files and lockfiles). These are guides, not gates: split larger tasks, or record in the task card's Size check why the task cannot be split.
- When review starts, a task has one implementation commit; on Standard and Full routes the tests commit comes before it. Refactoring after green and review fixes are follow-up commits for the same task, or are squashed before merge.
- When a task card exists, each commit message names the task and the criteria it covers on their own lines: `Task: <id>` and `AC: <ids>`.
- When the owner keeps a larger task in one ticket, branch, and pull request split into phases, each phase is a task: its own folder and task card, checkpoint, handoff and fresh session, and the commits and review its route requires. Before merge, run a final fresh-context review of the whole branch diff from its base, so problems between phases are not missed. When each phase is merged as its own pull request, each phase's review is its final review. Phase reviews on a shared branch run targeted checks and the tests related to the phase; the full checks, and on Full the clean checkout, run in the final whole-branch review after the last phase. A push between phases still follows the check scope in step 7.
- This commit sequence sets the order; it does not grant permission to commit. When local or owner rules require approval before a commit, ask before each one, including tests and plan commits. Without any rule about commits, say at the checkpoint that the task commits on its branch, so the approval covers them; on Direct and Fast leave the change uncommitted and offer the commit. When the owner does not let agents commit, prepare each commit in this order, give the human its exact commands, and wait until it exists. A subagent that cannot reach the human leaves its changes uncommitted; the session that talks to the human asks and commits. Commit only the intended paths (`git add <paths>` for new files, then `git commit -- <paths>`), never `git add -A` or `.`, and never amend a pushed commit.
- Prepare the pull request description from [`templates/pr-body.md`](templates/pr-body.md), describing the change and each criterion in words, not only by ID. Ask to push and to open the pull request in one question, naming the branch, base, and title (the squash message's first line); that template lists the GitLab and GitHub commands. Opening it needs the human's explicit approval; if the project map lists deploys on pull request open, say so when asking. Put the proposed squash commit message in full in the chat in the completion report, the description too unless you open the pull request with it, and repeat the squash commit message in full in the message that reports the push: never only as a path to a task file, a reference to an earlier message, or with shortened lists.
- The squash commit message is a summary of the change in words plus one `Task:` and `AC:` pair for each task on the branch, without the `Acceptance plan hash` line, which belongs to the plan commit. Merging usually needs the human's approval and is often done in the hosting tool, whose default message is the pull request title, often taken from the first commit (the tests commit). When you do not open the pull request, propose its title and remind the human to paste the squash block into the merge dialog. When the human asks you to merge, pass the message yourself with the command from that template. Before saying whether a pull request exists or was merged, check the hosting tool (its CLI or API) or say that it was not checked; git ancestry cannot see a squash merge. After a squash merge the task card's commit SHAs remain only on the pull request ref.
- Prefer one observable behavior per task.

### 6. Derive tests from requirements

Choose the cheapest test level that proves observable behavior. On Standard and Full routes, tests come from a different context than the implementation: a separate subagent or session writes them from the acceptance criteria.

Before implementation, a new test should fail for the expected behavioral reason—not because of a broken import, invalid fixture, or environment failure. The implementer must not delete, skip, or weaken an agreed test.

On Standard and Full routes, the test author commits the agreed tests before any implementation, and the task card records `Tests commit: <sha>`. Whenever step 8a will apply (a human-facing interaction changes, or there is no test runner), the test author also writes the Plan section of the task's `acceptance.md` from the criteria and commits it with the tests, or alone when there is no runner; the task card records `Acceptance plan commit: <sha>` in order like tests commits. The Plan is read-only for the implementer and the tester. When task artifacts are not committed (the local workflow keeps task folders out of git), the acceptance plan commit is the commit whose message carries `Acceptance plan hash: <hash>`, computed with the command in [`templates/acceptance.md`](templates/acceptance.md): the tests commit, or an empty commit (`git commit --allow-empty`) when there is no test runner or for a plan fix after approval. Git then shows the hash existed before the implementation commit, and every rule here about acceptance plan commits applies unchanged. The tester and the reviewer re-run the command and compare it with the latest recorded hash; any difference is blocking.

- The tests commit contains tests plus only the minimal stubs or interfaces needed for them to compile and fail for the expected behavioral reason; no behavior.
- The implementer does not change agreed test files afterwards. A wrong test is escalated: after the human or reviewer agrees, the test author fixes it in a new tests-only commit, and the task card lists every tests commit in order (`Tests commit: <sha1>, <sha2>`).
- New tests added after the tests commit are allowed.
- Do not write implementation code before the tests commit exists for the criteria it covers, and never commit tests while an uncommitted implementation sits in the working tree: a hook would then pass the new tests against it. A plan fix that adds or changes criteria is committed before their implementation. Before the first implementation edit, run `scripts/check-task.sh --before-code` on the task card and fix every FAIL.
- When a Direct or Fast task escalates to Standard or Full mid-task, set the unfinished implementation aside (`git stash push -u -- <paths>`), create the tests commit, restore the work, and note in the task card which code predates it.
- If a git hook rejects the tests commit, or a later tests-only commit, because the new tests fail (for example a pre-commit hook that runs related tests), follow the owner's decision recorded in the local workflow's Local additions, such as bypassing hooks for that one commit after running the hook's other checks by hand. Without a recorded decision, stop and ask. Never skip, weaken, or mark tests as expected failures to get past the hook, and never bypass hooks without that decision. On any other commit or push, merge commits included, skip a hook only when the approval request said so.

Before review, run `scripts/check-tests-diff.sh --repo <target> --tests-commit <latest sha> <base>` from the playbook checkout. In a target repository that is a read-only clone at the pinned revision in a temporary directory outside the target, fetched as the local workflow describes (a shallow clone of a tag, or a shallow fetch of a full commit SHA), or an installed agent-playbook plugin of exactly that version; pass the target's path as `--repo`, and delete the clone when the task no longer needs it. If it cannot be fetched, ask the human before recording `not run`; in a run with no human to ask, record it and flag it in the report. It diffs from the merge base and reports deleted, renamed-away, or moved test files, removed test definitions, added skip or focus markers, fewer assertions, commented-out tests, changed test configuration, and agreed tests changed after the tests commit. It is a heuristic with known blind spots: it does not detect an assertion weakened in place (for example `== 3` changed to `is not None`) or a test wrapped in a block comment or a dead condition. The reviewer therefore reads the test diff from the tests commit to the head and explains every reported item; a clean result is not proof.

### Repositories without a test runner

When the repository has no test runner (the AGENTS.md test command is the marker `none configured`, not a command to run, and the project map's Test row says `none found`):

- At the Standard or Full checkpoint, propose adding a test runner as a separate decision, with a recommendation. If the owner agrees, adding it is its own task before this one; never install one as part of a task without that approval.
- Until a runner exists, the acceptance plan replaces the tests commit. The test author, a different context than the implementer, writes the Plan section of the task's `acceptance.md` from [`templates/acceptance.md`](templates/acceptance.md) and commits it before implementation; the task card records `Acceptance plan commit: <sha>`. The implementer never edits the Plan section; a wrong step is escalated like a wrong test and fixed in a new plan-only commit.
- Still run every verified check the project has, such as type checks, linters, and builds, and run the acceptance check from [`roles/acceptance-tester.md`](roles/acceptance-tester.md) before review.
- `check-tests-diff.sh` does not apply; record `n/a — no test runner` in the task card's Tests commit and in the Test integrity sections.
- A scaffolding task creates the runner, so it follows this section too: its plan lists the commands that must work, and the runner and first test arrive with the implementation.
- Direct and Fast tasks use the verified build, type, or lint checks plus a manual check of the changed behavior, and report `no automated tests`.
- When a Direct or Fast task escalates to Standard or Full, create the acceptance plan commit at that point, as a tests commit would be created.

### 7. Implement

Follow [`roles/implementer.md`](roles/implementer.md). Keep the diff scoped, follow project conventions, preserve compatibility unless explicitly changed, and run relevant checks. Before each intermediate commit run targeted checks on the changed files (the project map's targeted checks: lint, format, related tests); a pre-commit hook that runs them counts. On a tests commit the new tests are expected to fail for the behavioral reason, so run only lint and format. Do not run the full checks on intermediate commits. The full checks are the commands on the project map's Full checks line (without that line, every verified lint, static analysis, test, and build command, including repository-wide lint). They must pass once on the exact commit that is pushed or handed to the human: a reviewer's clean-checkout run on that commit counts, and so does a pre-push hook for the commands it runs, but only once it has run on that commit; before asking to push, run by hand only the full checks the hook does not run. When the hook reruns checks a reviewer already ran on that commit, accept it without bypassing it or adding a manual run. Report each full check that did not run on that commit as `not run` with the reason. After review fixes, run them again on the new final commit, or, when the owner allows it, rely on targeted checks plus CI and say so in the report. When the project map has no targeted checks row, propose one at the checkpoint and until then lint and format only the changed files with the verified tools. Scope rules in the capability map that name full commands apply to the final run, not to intermediate commits. Local additions and owner rules take precedence. Separate results actually observed from conclusions inferred by reading code.

### 8. Hand off primary evidence

Use [`templates/handoff.md`](templates/handoff.md) whenever a fresh session continues the work, which on Standard and Full routes is always. The handoff should point to the original request, accepted specification, relevant files, completed work, open decisions, checks, and next action. Do not make the implementer's narrative the reviewer's only source of requirements.

### 8a. Check acceptance in the running software

On Standard and Full routes, when a human-facing interaction changed or the repository has no test runner, run [`roles/acceptance-tester.md`](roles/acceptance-tester.md) in a fresh context before review. It follows the Plan section of the task's `acceptance.md` in the running software, with the repository's browser tool when one is configured, and records evidence per criterion. It never uses production, real customer accounts, or real payments, and it installs nothing. A `fail` is always blocking. A `not run` criterion needs explicit owner acceptance, asked for in the chat before review and recorded with the quoted reply in `acceptance.md`; without it the change is not approved. Acceptance finishes before review starts, so the reviewer gets its Results; do not run them in parallel. When a human-facing interaction changes after the acceptance run (a fix, or a new or changed criterion), re-run the affected Plan steps before review, or before push when the change comes after review, and add them to the Results.

### 9. Review independently

Start a fresh reviewer session (required on Standard and Full; see [Context and models](#context-and-models)) and follow [`roles/reviewer.md`](roles/reviewer.md). Provide the original request, specification/acceptance criteria, relevant contracts, diff, and repository access. For each acceptance criterion, find implementation and test evidence. Findings require a concrete counterexample, user impact, and location. Commits added after review (fixes, follow-ups) get a short fresh-context review of their diff before push; push them unreviewed only after the owner accepts that in the chat. Each such review adds a new `Reviewed commit: <sha>` line to the report, and the owner's acceptance goes in the task card as `Accepted without review: <sha> <YYYY-MM-DD> "<reply>"`.

Commit acceptance Results before review starts, and the review report and card status after it. A later commit that changes only this task's records (the task card, the review report, a handoff, or `acceptance.md` Results) needs no new review and no repeated full checks; `check-task.sh` verifies that nothing else changed since the reviewed commit. A missing artifact whose trigger applies (UX flow, acceptance plan, architecture) is a blocking finding. On Standard/Full, before asking to push, run the playbook's `scripts/check-task.sh` on the task card with `--review`, `--pr` (the whole pull request text), and `--acceptance` when it exists; its header lists what it checks. Fix the cause of every FAIL before asking to push, or show it with the question when only the owner can settle it.

On Full routes the reviewer runs the checks from a clean checkout: a fresh clone or worktree with a clean dependency install, so "works on my machine" state cannot hide failures. Put it outside the repository directory and remove it after the review; a checkout inside the repository (some tools create worktrees there) makes repository-wide commands such as lint scan every copy. On Standard routes a clean checkout is recommended.

### 10. Ship and observe

On Direct and Fast routes the final report is short: what was done, checks run and not run, the squash commit message when there are commits, and the next action; the pull request's Test integrity and Security checks sections may say `n/a — Direct/Fast`. For Standard and Full routes:

- Make sure the full verified checks passed on the exact commit being pushed (see [7. Implement](#7-implement); a passing run on that commit is not repeated), and run the project map's security commands (`Security: static analysis`, `Security: dependency audit`) when they exist. If a Full-route repository has none, record the gap as a risk and propose adding them as a separate human decision; never install scanners as part of a task.
- Run a dynamic scan (DAST) only on Full routes with a web surface and an existing staging or preview environment; otherwise record it as not run with the reason.
- When the repository has a staging or preview environment, exercise the acceptance criteria there, not only locally.
- Update the changelog only when the repository keeps a changelog, in its format; otherwise the release note stays in the pull request.
- Prepare release and rollback information, and monitor signals related to the change after deployment. Monitoring duration and thresholds come from the target service's operational context, not a universal number.

### 11. Retain useful knowledge

Keep specifications, contracts, important ADRs, and durable project-map improvements. Remove or archive temporary task mechanics according to repository policy. When a failure reveals a repeated discovery problem, update the project map, workflow, test suite, or CI so the next agent benefits.

## Evidence rules

- Cite file paths, commands, test names, or observable results.
- Say “not run” when a check was not run and explain why.
- Do not equate a green build with completion of every acceptance criterion.
- Do not claim production safety from local tests alone.
- Treat cross-repository and operational facts as unknown until verified.
