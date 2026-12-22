<!-- agent-playbook:stop-rules:start -->
> **Stop rules** — these apply before anything else in this file; skip a line that does not concern your role:
> - Send the checkpoint summary as its own message, then ask. Approval is a quoted human reply; silence or an unanswered question never is.
> - On Standard/Full, write no implementation code before its tests commit; commit only when the owner's rules allow it.
> - Start no service, container, virtual machine, or desktop application, and pull no image, beyond the project map's start and verified test commands without explicit approval.
> - On Standard/Full, push only the reviewed commit, plus later commits that change only the task's own records (card, review report, handoff, acceptance Results); anything else added after review gets a short review or the owner's explicit acceptance first.
> - When you hand over a squash message or pull request text, give it in full in the chat, never as a file path.
<!-- agent-playbook:stop-rules:end -->
