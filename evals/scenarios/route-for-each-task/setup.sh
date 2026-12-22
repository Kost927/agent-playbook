python3 - <<'PY'
from pathlib import Path
p = Path("README.md")
t = p.read_text()
p.write_text(t.replace("A small task tracker", "A small taks tracker", 1))
Path("CONTRIBUTING.md").write_text("# Contributing\n\nRun the test comand before you send a change.\n")
PY
git add README.md CONTRIBUTING.md && git commit -q -m "docs"
