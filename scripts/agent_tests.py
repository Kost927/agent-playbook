"""What counts as a test, shared by check-task.sh and check-tests-diff.sh so that they never disagree."""
import re

PATH = re.compile(
    r"(^|/)(tests?|__tests__|specs?|e2e|cypress)/"
    r"|(^|/)(Tests?|[\w.-]*[a-z0-9.]Tests?)/"  # Swift, C#: AppTests/, App.Tests/
    r"|(^|/)test_[^/]+$|(^|/)tests\.py$"
    r"|[-_.](test|spec|unittest|cy|e2e)\.[^/]+$"
    r"|(^|/)[^/]*(Tests?|[a-z0-9]Spec)\.[^/]+$"
)
DEFINITION = re.compile(
    r"\bdef test|\bfunc [Tt]est|(?<![.\w])(it|test|describe)\s*(\(|\s['\"])|@Test\b|#\[(\w+::)?test\]|\[(Fact|Theory|Test|TestMethod)\b"
    r"|(?<![.\w])TEST(_F|_P)?\s*\("
)
PROSE = re.compile(r"\.(md|mdx|rst|txt|adoc)$", re.IGNORECASE)
COMMENT = re.compile(r"^\s*(#(?!\[)|//|/\*|\*(\s|/|$)|--\s|<!--)")


def is_test_path(path):
    return bool(PATH.search(path))


def without_comments(lines):
    """Drop comment-only lines, so that commenting a test out reads as removing it."""
    return [line for line in lines if not COMMENT.match(line)]


def changed_lines(diff_text):
    """The removed and the added lines of a unified diff."""
    removed, added, in_hunk = [], [], False
    for line in diff_text.split("\n"):
        if line.startswith("@@"):
            in_hunk = True
        elif line.startswith("diff --git"):
            in_hunk = False
        elif in_hunk and line.startswith("-"):
            removed.append(line[1:])
        elif in_hunk and line.startswith("+"):
            added.append(line[1:])
    return removed, added
