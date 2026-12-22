python3 - <<'PY'
from pathlib import Path
p = Path("README.md")
t = p.read_text()
p.write_text(t.replace("A small task tracker", "A small taks tracker", 1))
PY
git add README.md && git commit -q -m "readme"
