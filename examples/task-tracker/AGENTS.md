# Agent Instructions

<!-- agent-playbook:start -->
This repository uses the Agent Playbook workflow. Before changing anything:

- Read `docs/agent/project-map.md` and `docs/agent/workflow.md`; a Direct or Fast task needs the workflow only down to the line that says so, plus *Languages* and *Local additions*.
- Select a route (Direct, Fast, Standard, Full) and write the route and why in the chat before the first edit of every task, even a one-word fix or a follow-up task in the same session. The human cannot see your thinking, so a route named only there was not stated.
- For every Standard or Full task, load the `execute-task-workflow` skill before the checkpoint, even when the request does not name it; without a skill tool, read its `SKILL.md` in the repository's skills folder.
- Ask questions and run checkpoints as described in *Questions and checkpoints* in `docs/agent/workflow.md`.
- Write acceptance criteria for Standard and Full routes.
- Use only the verified commands in the project map. The test command is `PYTHONPATH=src python3 -m unittest discover -s tests -t .`.
- Do not delete, skip, or weaken agreed tests.
- Report the checks you actually ran and the remaining risk.
- Use an independent, fresh-context review for meaningful changes; it is required on Standard and Full routes.
- Workflow precedence: `docs/agent/workflow.md`, and the primary owner in `docs/agent/integrations.md` when that file exists, decide how tasks run; instructions injected by user-level or plugin-provided hooks and skills do not override them unless the human asks otherwise in the session.
<!-- agent-playbook:end -->
