#!/usr/bin/env bash
# doctor's "Plugin updates" rows read each plugin's version from its own
# repository on GitHub. For claude-obsidian that is the fork's repository
# (the manifest's `homepage`), not the catalog it is installed through: the
# catalog has no .claude-plugin/plugin.json, so asking it always fails and the
# row could only ever say "update check skipped".
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/tsb-fork-update.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
source "$ROOT/tests/lib/fake-macos.sh" "$TEST_ROOT"

fork="$(node -e 'const m=require(process.argv[1]);console.log((m.claudePlugins[0].homepage||"").replace(/^https:\/\/github\.com\//,""))' "$ROOT/manifest.json")"
tested="$(node -e 'console.log(require(process.argv[1]).claudePlugins[0].testedVersion)' "$ROOT/manifest.json")"
[ -n "$fork" ] || fail "manifest has no claude-obsidian homepage"

# A curl stand-in that records every URL and answers only for the fork's repo.
mkdir -p "$TEST_ROOT/bin"
cat > "$TEST_ROOT/bin/curl" <<'SH'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in http*) url="$a" ;; esac; done
echo "${url:-}" >> "$TSB_CURL_LOG"
case "${url:-}" in
  "https://raw.githubusercontent.com/$TSB_FORK/main/.claude-plugin/plugin.json")
    printf '{"version":"%s"}\n' "$TSB_FORK_LATEST" ;;
  *) exit 22 ;;
esac
SH
chmod +x "$TEST_ROOT/bin/curl"

export HOME="$TEST_ROOT/home" XDG_CONFIG_HOME="$TEST_ROOT/config"
export TSB_CURL_LOG="$TEST_ROOT/curl.log" TSB_FORK="$fork"
mkdir -p "$HOME/.claude/plugins/cache/catalog/claude-obsidian/$tested" "$TEST_ROOT/vault/wiki"
: > "$TSB_CURL_LOG"

run_doctor() {
  PATH="$TEST_ROOT/bin:$PATH" TSB_FORK_LATEST="$1" bash "$ROOT/bin/doctor.sh" "$TEST_ROOT/vault" 2>&1 \
    | grep -F "claude-obsidian (fork)" || true
}

row="$(run_doctor "$tested")"
grep -qF "https://raw.githubusercontent.com/$fork/main/.claude-plugin/plugin.json" "$TSB_CURL_LOG" \
  || fail "doctor did not ask the fork's repository ($fork); it asked: $(tr '\n' ' ' < "$TSB_CURL_LOG")"
printf '%s' "$row" | grep -q "update check skipped" && fail "fork row still says the check was skipped: $row"
printf '%s' "$row" | grep -q "(latest)" || fail "fork row does not report latest: $row"

row="$(run_doctor "99.0.0")"
printf '%s' "$row" | grep -q "v99.0.0 available" || fail "fork row does not report a newer version: $row"

echo "ok - doctor reads the fork's version from $fork"
