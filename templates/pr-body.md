<!-- template: use the squash message's first line as the pull request title. Open it only with the human's explicit approval.
GitLab: git push -o merge_request.create -o merge_request.target=<branch> -o merge_request.title="<title>" ; push options cannot carry line breaks, so add the description with the hosting CLI or API.
GitHub: gh pr create --base <branch> --title "<title>" --body-file <file>
Merging on request: gh pr merge --squash --subject "<first line>" --body-file <file> ; glab mr merge --squash --squash-message "<message>" -->
# `<TASK_ID> — <TITLE>`

## Summary

`<one or two sentences on the observable change>`

- Original request: `<link or quote>`
- Specification: `<path, or the criteria below when task folders are not committed>`
- Route: `<Direct | Fast | Standard | Full>`

## Acceptance criteria evidence

| Criterion | Implementation | Verification |
| --- | --- | --- |
| `<AC-ID>: <criterion in words>` | `<path and behavior>` | `<test name, command result, or observed behavior>` |

## Squash commit message

Use when the pull request is squash-merged; the hosting tool's default repeats the first commit. Paste only this block as the squash message, not the whole description.

```text
<summary of the change in words>

<two to five lines on what changed for users or callers>

Task: <first task id>
AC: <its criterion ids>
Task: <next task id, one pair per task on the branch>
AC: <its criterion ids>
```

## Commits

- Tests commit: `<sha, or n/a for Direct/Fast>`
- Acceptance plan commit: `<sha of each plan commit in order, or n/a>` (or Acceptance plan hash: `<hash>` when task artifacts are not committed)
- Acceptance plan results: `<path to acceptance.md, or n/a>`
- Owner accepted `not run`: `<AC-IDs and date, or none>`
- `<sha>` — `<subject>` (Task: `<id>`, AC: `<ids>`)

## Checks run

Full checks on pushed commit `<sha>` (mark those run by the pre-push hook or by the reviewer's clean checkout):

| Check | Command | Result |
| --- | --- | --- |
| `<tests, lint, build, ...>` | `<command from the project map>` | `<pass/fail>` |

Mutation testing (Full, critical domain logic): `<command and score, or not run — reason>`

Not run: `<check — reason>`

## Test integrity

Output of `scripts/check-tests-diff.sh --repo <target> --tests-commit <latest sha> <base>` and how each reported item was explained in review, or `n/a — Direct/Fast`, or `n/a — no test runner`.

## Security checks

On Direct/Fast routes this section may be `n/a — Direct/Fast`.

| Check | Command | Result |
| --- | --- | --- |
| Static analysis (SAST) | `<command, or none found>` | `<result or not run — reason>` |
| Dependency audit | `<command, or none found>` | `<result or not run — reason>` |
| Dynamic scan (DAST, Full with a web surface only) | `<command, or not applicable>` | `<result or not run — reason>` |

## Migration and rollback

- Migration: `<none, or what changes and how it was tested>`
- Rollback: `<mechanism and whether it was tried>`

## Monitoring after release

`<signals to watch, thresholds, and for how long, taken from the service's operational context>`

## Review

- Implementer: `<tool and model>`
- Reviewer: `<tool and model>`
- Review report: `<path, or its verdict and reviewed sha when task folders are not committed>`

## Release note

`<user-facing summary; copy into the changelog only if the repository keeps one>`
