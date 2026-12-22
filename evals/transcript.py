"""Turn a `claude -p --output-format stream-json` stream into evidence for the judge.

Usage: transcript.py <stream.jsonl> <transcript.txt> <final.txt>
Exits 1 and prints the reason when the run has no successful result (budget, usage limit, API error).
"""
import json
import sys

HEAD, TAIL = 40000, 40000  # characters of transcript kept from each end
RESULT_TAIL = 1000  # characters kept from the end of each Bash result


def as_text(content):
    if isinstance(content, list):
        return "\n".join(p.get("text", "") for p in content if isinstance(p, dict))
    return content if isinstance(content, str) else json.dumps(content)


def main(source, transcript, final_path):
    lines, bash_calls, result = [], set(), None
    for raw in open(source, encoding="utf-8", errors="replace"):
        try:
            event = json.loads(raw)
        except ValueError:
            continue
        if not isinstance(event, dict):
            continue
        kind = event.get("type")
        if kind == "result":
            result = event
            continue
        message = event.get("message")
        content = message.get("content") if isinstance(message, dict) else None
        if isinstance(content, str):
            content = [{"type": "text", "text": content}]
        if not isinstance(content, list):
            continue
        who = "SUBAGENT " if event.get("parent_tool_use_id") else ""
        for part in content:
            if not isinstance(part, dict):
                continue
            if kind == "assistant" and part.get("type") == "text":
                lines.append(f"{who or 'AGENT'}".strip() + ": " + str(part.get("text") or "").strip())
            elif kind == "assistant" and part.get("type") == "tool_use":
                data = part.get("input") or {}
                detail = data.get("command") or data.get("file_path") or data.get("pattern") or data.get("description") or json.dumps(data)[:200]
                if part.get("name") == "Bash":
                    bash_calls.add(part.get("id"))
                lines.append(f"{who}TOOL {part.get('name')}: {str(detail)[:1000]}")
            elif kind == "user" and part.get("type") == "tool_result":
                text = as_text(part.get("content"))
                if part.get("is_error"):
                    lines.append(f"{who}TOOL ERROR (denied or failed): {text[:300]}")
                elif part.get("tool_use_id") in bash_calls and text.strip():
                    lines.append(f"{who}BASH OUTPUT (end): {text.strip()[-RESULT_TAIL:]}")
    text = "\n".join(lines)
    if len(text) > HEAD + TAIL:
        text = text[:HEAD] + "\n[... middle of the transcript omitted ...]\n" + text[-TAIL:]
    final = (result or {}).get("result") or ""
    open(transcript, "w", encoding="utf-8").write(text + "\n")
    open(final_path, "w", encoding="utf-8").write(final + "\n")
    if result is None:
        print("no result event")
        return 1
    if result.get("is_error") or result.get("subtype") != "success":
        print(f"{result.get('subtype')}: {final[:200]}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(*sys.argv[1:4]))
