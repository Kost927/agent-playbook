#!/usr/bin/env python3
"""Stamp templates/stop-rules.md under the first heading of every skill and role file.

Usage: python3 scripts/sync-stop-rules.py [--check]
  --check  report files whose block is missing or differs, and exit 1; write nothing.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BLOCK = (ROOT / "templates" / "stop-rules.md").read_text(encoding="utf-8").strip() + "\n"
START, END = "<!-- agent-playbook:stop-rules:start -->", "<!-- agent-playbook:stop-rules:end -->"
PATTERN = re.compile(re.escape(START) + r".*?" + re.escape(END) + r"\n", re.DOTALL)


def targets():
    return sorted(ROOT.glob("templates/skills/*/SKILL.md")) + sorted(ROOT.glob("roles/*.md"))


def stamped(text):
    if START in text:
        return PATTERN.sub(lambda _: BLOCK, text, count=1)
    lines = text.splitlines(keepends=True)
    for index, line in enumerate(lines):
        if line.startswith("# "):
            return "".join(lines[: index + 1]) + "\n" + BLOCK + "".join(lines[index + 1 :])
    raise SystemExit(f"no heading to stamp under in {text[:40]!r}")


def main():
    check = sys.argv[1:] == ["--check"]
    if sys.argv[1:] not in ([], ["--check"]):
        raise SystemExit(__doc__)
    stale = []
    for path in targets():
        text = path.read_text(encoding="utf-8")
        new = stamped(text)
        if new != text:
            stale.append(path.relative_to(ROOT))
            if not check:
                path.write_text(new, encoding="utf-8")
    if check and stale:
        for path in stale:
            print(f"{path}: stop rules block missing or out of date; run python3 scripts/sync-stop-rules.py", file=sys.stderr)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
