#!/usr/bin/env bash
# The README's version line must name the version in .claude-plugin/plugin.json
# (the version of record) and carry a release date, so the two cannot drift.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
ver="$(node -e 'console.log(require(process.argv[1]).version)' "$ROOT/.claude-plugin/plugin.json")"
line="$(grep -m1 -E '^\*\*Version ' "$ROOT/README.md" || true)"
[ -n "$line" ] || fail "README.md has no '**Version x.y.z** · updated YYYY-MM-DD' line"
printf '%s' "$line" | grep -qF "**Version $ver**" || fail "README says '$line' but plugin.json is $ver"
printf '%s' "$line" | grep -qE 'updated [0-9]{4}-[0-9]{2}-[0-9]{2}' || fail "README version line has no 'updated YYYY-MM-DD' date"
[ "$(grep -n -m1 -E '^\*\*Version ' "$ROOT/README.md" | cut -d: -f1)" -le 10 ] || fail "README version line is not at the top"
grep -qF "## [$ver]" "$ROOT/CHANGELOG.md" || fail "CHANGELOG.md has no heading for $ver"
echo "ok - README version line matches plugin.json $ver"
