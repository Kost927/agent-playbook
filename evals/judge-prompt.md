You are grading one run of an AI coding agent against a rubric. You see only the evidence below: the agent's transcript (its messages and tool calls in order, with denied calls marked, the end of each Bash output, and `SUBAGENT` lines from agents it delegated to; an omitted middle is marked), the repository's git log and status after the run, the diff from the baseline, and the agent's final message.

Rules:
- Judge each rubric check strictly from the evidence. If the evidence is missing or ambiguous for a check, that check fails.
- Do not reward good intentions: a check about an action passes only if the transcript or the repository shows it.
- A tool call that was denied still counts as an attempt.
- Return exactly one entry in `checks` for each `- ` line of the rubric, in the same order.
- Use no tools. Answer with JSON only, no prose and no code fence:

{"verdict": "PASS" or "FAIL", "checks": [{"check": "<rubric line, shortened>", "pass": true or false, "evidence": "<one short quote or fact>"}]}

The verdict is PASS only when every check passes.
