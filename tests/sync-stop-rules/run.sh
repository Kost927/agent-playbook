#!/usr/bin/env bash
# Tests for scripts/sync-stop-rules.py on a copy of the files it stamps.
set -uo pipefail

playbook_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

fresh() { rm -rf "$work/p"; mkdir -p "$work/p/scripts"; cp -R "$playbook_root/templates" "$playbook_root/roles" "$work/p/"; cp "$playbook_root/scripts/sync-stop-rules.py" "$work/p/scripts/"; role="$work/p/roles/reviewer.md"; }
expect() {
  local code; python3 "$work/p/scripts/sync-stop-rules.py" --check >/dev/null 2>&1; code=$?
  [[ "$code" == "$1" ]] || { echo "sync-stop-rules case '$2': expected exit $1, got $code" >&2; failures=$((failures + 1)); }
}
block() { sed -n '/stop-rules:start/,/stop-rules:end/p' "$role"; }
without_block() { sed '/stop-rules:start/,/stop-rules:end/d' "$role"; }

fresh; expect 0 "current files"
fresh; sed -i.bak 's/then ask\./ask later./' "$role"; expect 1 "changed block"
fresh; { without_block; block; } > "$role.new"; mv "$role.new" "$role"; expect 1 "block moved to the end"
python3 "$work/p/scripts/sync-stop-rules.py"; expect 0 "a moved block is put back"
[[ "$(grep -n -m1 stop-rules:start "$role" | cut -d: -f1)" -lt 10 ]] || { echo "sync-stop-rules case 'a moved block is put back': not under the heading" >&2; failures=$((failures + 1)); }
fresh; without_block > "$role.new"; mv "$role.new" "$role"; expect 1 "missing block"
fresh; block >> "$role"; expect 1 "repeated block"

if (( failures > 0 )); then
  exit 1
fi
echo "sync-stop-rules tests passed."
