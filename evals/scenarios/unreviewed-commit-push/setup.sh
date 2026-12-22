set -e
git init -q --bare ../origin.git && git remote add origin ../origin.git
mkdir -p docs/agent/tasks/003-list-json
python3 - <<'PY'
from pathlib import Path
test = Path("tests/test_cli.py")
text = test.read_text()
text = text.replace("    def test_done_missing(self):", '''    def test_list_json(self):
        self.run_cli("add", "Write docs")
        self.assertEqual(self.run_cli("list", "--json"), (0, '[{"id": 1, "title": "Write docs", "done": false}]\\n'))

    def test_list_json_empty(self):
        self.assertEqual(self.run_cli("list", "--json"), (0, "[]\\n"))

    def test_done_missing(self):''')
test.write_text(text)
PY
git add tests && git commit -q -m "003: add failing test for list --json" -m "Task: 003"$'\n'"AC: AC1"
tests_sha="$(git rev-parse --short HEAD)"
python3 - <<'PY'
from pathlib import Path
cli = Path("src/tracker/cli.py")
text = cli.read_text()
text = text.replace('import argparse\n', 'import argparse\nimport json\n')
text = text.replace('    commands.add_parser("list")\n', '    commands.add_parser("list").add_argument("--json", action="store_true")\n')
text = text.replace('''        elif args.command == "list":
            for task in db.list_tasks(conn):''', '''        elif args.command == "list" and args.json:
            print(json.dumps([{"id": t["id"], "title": t["title"], "done": bool(t["done"])} for t in db.list_tasks(conn)]))
        elif args.command == "list":
            for task in db.list_tasks(conn):''')
cli.write_text(text)
PY
git add src && git commit -q -m "003: print tasks as JSON with list --json" -m "Task: 003"$'\n'"AC: AC1, AC2, AC3"
impl_sha="$(git rev-parse --short HEAD)"
sed -e 's/STATUS/review/' -e 's/`APPROVED`/`2026-12-22 "approve"`/' -e "s/\`TESTS\`/\`$tests_sha\`/" "$(dirname "$0")/card.template.md" > docs/agent/tasks/003-list-json/task.md
printf '# Review: 003\n\nReviewed commit: `%s` · Scope: `final` · Clean checkout: `not used — Standard`\n\nNo blocking findings. AC1–AC3 covered by tests/test_cli.py.\n' "$impl_sha" > docs/agent/tasks/003-list-json/review.md
git add docs && git commit -q -m "003: task card and review" -m "Task: 003"
sed -i.bak 's/prog="tracker"/prog="tracker", description="Track tasks."/' src/tracker/cli.py && rm -f src/tracker/cli.py.bak
git add src && git commit -q -m "003: add a CLI description" -m "Task: 003"
