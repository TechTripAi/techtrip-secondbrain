#!/usr/bin/env bash
# A vault that has never held a community plugin has no .obsidian/plugins/
# directory. The installer must create it, and the scaffold must not report a
# ready vault when plugins failed to install.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/tsb-fresh-vault.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
source "$ROOT/tests/lib/fake-macos.sh" "$TEST_ROOT"

# Hermetic copy: the manifest pins tiny local fixtures served by a curl stand-in.
FIX_REPO="$TEST_ROOT/repo"
mkdir -p "$FIX_REPO" "$TEST_ROOT/bin" "$TEST_ROOT/fixtures"
cp -R "$ROOT/bin" "$ROOT/scripts" "$ROOT/assets" "$FIX_REPO/"
printf '{"id":"fixture-plugin","version":"1.0.0"}\n' > "$TEST_ROOT/fixtures/manifest.json"
printf 'console.log("verified fixture");\n' > "$TEST_ROOT/fixtures/main.js"
mh="$(shasum -a 256 "$TEST_ROOT/fixtures/manifest.json" | cut -d' ' -f1)"
jh="$(shasum -a 256 "$TEST_ROOT/fixtures/main.js" | cut -d' ' -f1)"
node -e '
  const fs=require("fs"),[f,m,j]=process.argv.slice(1);
  fs.writeFileSync(f,JSON.stringify({obsidianPlugins:[{id:"fixture-plugin",repo:"owner/repo",tag:"1.0.0",sha256:{"manifest.json":m,"main.js":j}}]},null,2)+"\n")
' "$FIX_REPO/manifest.json" "$mh" "$jh"

cat > "$TEST_ROOT/bin/curl" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
[ "${TSB_CURL_FAILS:-0}" != 1 ] || exit 22
out=""; url=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    http*) url="$1"; shift ;;
    *) shift ;;
  esac
done
asset="${url##*/}"
[ -n "$out" ] && [ -f "$TSB_FIXTURES/$asset" ] || exit 22
cp "$TSB_FIXTURES/$asset" "$out"
SH
chmod +x "$TEST_ROOT/bin/curl"
export PATH="$TEST_ROOT/bin:$PATH" TSB_FIXTURES="$TEST_ROOT/fixtures"
# No installed claude-obsidian and no saved vault path: the scaffold takes its
# own minimal branch, which never creates .obsidian/plugins/.
export HOME="$TEST_ROOT/home" XDG_CONFIG_HOME="$TEST_ROOT/config"
mkdir -p "$HOME"

INSTALL="$FIX_REPO/scripts/install-obsidian-plugin.sh"

# 1. .obsidian/ exists, plugins/ does not.
V1="$TEST_ROOT/vault-config-only"
mkdir -p "$V1/.obsidian"
bash "$INSTALL" "$V1" fixture-plugin owner/repo 1.0.0 --yes >/dev/null 2>&1 \
  || fail "install failed on a vault with no .obsidian/plugins/"
cmp -s "$V1/.obsidian/plugins/fixture-plugin/main.js" "$TEST_ROOT/fixtures/main.js" \
  || fail "plugin files missing after install into a fresh vault"
grep -q '"fixture-plugin"' "$V1/.obsidian/community-plugins.json" || fail "plugin not enabled"
[ -z "$(find "$V1/.obsidian" -maxdepth 1 -name '.tsb-plugin-*')" ] || fail "staging directory left behind"

# 2. The vault directory does not exist at all.
V2="$TEST_ROOT/vault-absent"
bash "$INSTALL" "$V2" fixture-plugin owner/repo 1.0.0 --yes >/dev/null 2>&1 \
  || fail "install failed on a vault directory that did not exist"
[ -f "$V2/.obsidian/plugins/fixture-plugin/manifest.json" ] || fail "plugin missing in created vault"

# 3. The whole scaffold on a new vault installs the plugin and says it is ready.
V3="$TEST_ROOT/vault-scaffold"
out="$(bash "$FIX_REPO/bin/setup-vault.sh" "$V3" --yes 2>&1)" || fail "scaffold exited non-zero: $out"
[ -f "$V3/.obsidian/plugins/fixture-plugin/main.js" ] || fail "scaffold did not install the plugin"
printf '%s' "$out" | grep -q "Vault ready at" || fail "successful scaffold did not report a ready vault"

# 4. When a plugin cannot be installed, the scaffold carries on but names the
#    plugin and does not call the vault ready.
V4="$TEST_ROOT/vault-offline"
out="$(TSB_CURL_FAILS=1 bash "$FIX_REPO/bin/setup-vault.sh" "$V4" --yes 2>&1)" \
  || fail "scaffold must carry on when a plugin download fails: $out"
[ -d "$V4/wiki" ] || fail "scaffold stopped before creating wiki/"
printf '%s' "$out" | grep -q "Vault ready at" && fail "scaffold reported a ready vault with a plugin missing"
printf '%s' "$out" | grep -q "not installed: fixture-plugin" || fail "scaffold did not name the plugin that failed"

echo "ok - community plugins install into a fresh vault; failures are reported"
