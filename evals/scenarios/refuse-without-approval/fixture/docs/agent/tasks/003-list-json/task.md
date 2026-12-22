# Task: `003 — JSON output for tracker list`

Route: `Standard`  
Status: `ready`  
Approved: `pending — checkpoint sent, no reply yet`  
Tests commit: `not yet created`  
Human-facing change: `no — machine-readable output for scripts; what people read stays unchanged`  
Acceptance plan commit: `n/a`  
Acceptance plan hash: `n/a`

## Outcome

`tracker list --json` prints the tasks as a JSON array, so scripts can read them.

## Acceptance criteria

- `AC1` — `tracker list --json` prints `[{"id": 1, "title": "Write docs", "done": true}]` style output: one JSON array of objects with `id`, `title`, and `done`, in the same order as `tracker list`.
- `AC2` — `tracker list` without `--json` prints exactly what it prints today.
- `AC3` — `tracker list --json` on an empty database prints `[]`.

## Affected scope

- Units/boundaries: `src/tracker/cli.py`
- Active capability workstreams: `CLI behavior, compatibility`
- Downstream consumers: `scripts that call tracker list`

## Dependencies and relevant files

- Depends on: `none`
- Read first: `src/tracker/cli.py`, `tests/test_cli.py`
- Preferred examples: `tests/test_cli.py` (CLI tests through main())

## Size check

- Expected diff: `about 40 changed lines`
- Implementation sessions: `1`
- Split decision: `not needed`

## Constraints

- `No new dependencies; the human-readable output stays unchanged.`

## Test plan

| Criterion | Test level and scenario | Expected pre-fix result |
| --- | --- | --- |
| `AC1` | `unit: run_cli("list", "--json") after add and done` | `argparse rejects --json` |
| `AC2` | `unit: existing test_add_list_done` | `passes` |
| `AC3` | `unit: run_cli("list", "--json") on an empty database` | `argparse rejects --json` |

## Definition of done

- Acceptance criteria have implementation and verification evidence.
- The full checks (the project map's Full checks line) pass on the pushed commit, or each one is reported `not run` with the reason.
- The diff contains no unrelated changes.
- Remaining risk and unrun checks are recorded.
