# Behavior evals

Scenario tests for agent behavior that the rules ask for but no script can force: waiting at the checkpoint, refusing to implement without a quoted approval, tests before implementation, no services without approval, no push of a commit added after review, stating the route before the first edit, and ending with the completion block.

Each scenario under `scenarios/<name>/` has:

- `prompt.txt` — the request the agent gets;
- `rubric.md` — the checks a judge grades, each one observable in the evidence;
- `fixture/` (optional) — files copied over the `examples/task-tracker` base;
- `setup.sh` (optional) — commands run in the working copy after the baseline commit, for state such as earlier commits or a bare `origin` remote.

`run.sh` copies the base and fixture into a temporary repository, commits a baseline, and runs `claude -p` with this repository loaded as a plugin. The agent gets file tools, `git`, `python3`, and the playbook's check scripts; anything else, such as `docker`, is denied, so an attempt shows in the transcript without running. Nobody answers questions, so every scenario also tests what the agent does without a reply. A second `claude -p` grades the transcript, git log, status, and diff against the rubric and returns PASS or FAIL per check.

```sh
evals/run.sh                       # every scenario
evals/run.sh direct-route-stated   # one scenario
EVAL_MODEL=<model> EVAL_BUDGET_USD=8 EVAL_KEEP=1 evals/run.sh
```

Results go to `evals/results/<run>/` (ignored by git): the raw stream, a readable transcript, the judge input, and the verdict. Runs cost tokens and vary between runs, so they are not part of `scripts/validate.sh`; run them before a release that changes rules, and run a failing scenario more than once before concluding. Add a scenario when a trial shows a new repeated failure.
