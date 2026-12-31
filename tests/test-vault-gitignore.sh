#!/usr/bin/env bash
# Machine-local runtime state under .vault-meta/ (locks, the transport snapshot,
# caches, the hook log) must stay out of the vault's git history: it differs per
# machine, so on a two-machine vault it conflicts on every pull. The scaffold
# writes the ignore lines from manifest.json's vaultGitignore, adds only what is
# missing, and never rewrites what the user already has. doctor reports a vault
# that lacks them, and files that were committed before the lines existed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/tsb-vault-gitignore.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
source "$ROOT/tests/lib/fake-macos.sh" "$TEST_ROOT"

# Hermetic copy with no community plugins to download.
FIX_REPO="$TEST_ROOT/repo"
mkdir -p "$FIX_REPO"
cp -R "$ROOT/bin" "$ROOT/scripts" "$ROOT/assets" "$ROOT/.claude-plugin" "$FIX_REPO/"
node -e '
  const fs=require("fs"),m=require(process.argv[1]);
  m.obsidianPlugins=[];
  fs.writeFileSync(process.argv[2],JSON.stringify(m,null,2)+"\n")
' "$ROOT/manifest.json" "$FIX_REPO/manifest.json"
export HOME="$TEST_ROOT/home" XDG_CONFIG_HOME="$TEST_ROOT/config"
mkdir -p "$HOME"
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid \
       GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

want="$(node -e 'console.log((require(process.argv[1]).vaultGitignore||[]).join("\n"))' "$ROOT/manifest.json")"
[ -n "$want" ] || fail "manifest.json has no vaultGitignore list"
for must in .vault-meta/transport.json .vault-meta/locks/ .vault-meta/.wiki-lock.meta .vault-meta/hook.log; do
  printf '%s\n' "$want" | grep -qxF "$must" || fail "vaultGitignore lacks $must"
done

# 1. A new vault gets every line.
V="$TEST_ROOT/vault"
bash "$FIX_REPO/bin/setup-vault.sh" "$V" --yes >/dev/null 2>&1 || fail "scaffold failed"
while IFS= read -r line; do
  grep -qxF "$line" "$V/.gitignore" || fail "new vault .gitignore lacks $line"
done <<<"$want"

# 2. In a git vault the files really are ignored.
git -C "$V" init -q
mkdir -p "$V/.vault-meta/locks"
: > "$V/.vault-meta/transport.json"; : > "$V/.vault-meta/locks/x.lock"; : > "$V/.vault-meta/hook.log"
for f in .vault-meta/transport.json .vault-meta/locks/x.lock .vault-meta/hook.log; do
  git -C "$V" check-ignore -q -- "$f" || fail "$f is not ignored in a scaffolded vault"
done
git -C "$V" check-ignore -q -- .vault-meta/claude-obsidian-vault.json \
  && fail "the vault signature must stay tracked" || true

# 3. A second run changes nothing.
before="$(shasum -a 256 "$V/.gitignore")"
bash "$FIX_REPO/bin/setup-vault.sh" "$V" --yes >/dev/null 2>&1
[ "$before" = "$(shasum -a 256 "$V/.gitignore")" ] || fail "second run changed .gitignore"

# 4. An existing .gitignore keeps its lines, in order, with no trailing newline lost.
V2="$TEST_ROOT/vault-existing"
mkdir -p "$V2"
printf 'my-private/\n.vault-meta/transport.json\n# mine' > "$V2/.gitignore"
bash "$FIX_REPO/bin/setup-vault.sh" "$V2" --yes >/dev/null 2>&1
[ "$(sed -n 1p "$V2/.gitignore")" = "my-private/" ] || fail "user line 1 was changed"
[ "$(sed -n 3p "$V2/.gitignore")" = "# mine" ] || fail "user line 3 was joined to an added line"
[ "$(grep -cxF .vault-meta/transport.json "$V2/.gitignore")" = 1 ] || fail "an existing line was duplicated"
grep -qxF .vault-meta/hook.log "$V2/.gitignore" || fail "missing lines were not added to an existing .gitignore"

# 5. --dry-run writes nothing.
V3="$TEST_ROOT/vault-dry"
bash "$FIX_REPO/bin/setup-vault.sh" "$V3" --yes --dry-run >/dev/null 2>&1
[ ! -e "$V3/.gitignore" ] || fail "dry-run wrote .gitignore"

# 6. doctor: ok on a scaffolded vault; reports missing lines and files committed earlier.
doctor_row() { bash "$FIX_REPO/bin/doctor.sh" "$1" 2>&1 | grep -F "machine-local state" || true; }
printf '%s' "$(doctor_row "$V")" | grep -q "ok" || fail "doctor not ok on a scaffolded vault: $(doctor_row "$V")"

V4="$TEST_ROOT/vault-old"
mkdir -p "$V4/wiki" "$V4/.vault-meta"
git -C "$V4" init -q
: > "$V4/.vault-meta/.wiki-lock.meta"
git -C "$V4" add -A && git -C "$V4" commit -qm init
printf '%s' "$(doctor_row "$V4")" | grep -q "not ignored" || fail "doctor did not report missing ignore lines: $(doctor_row "$V4")"
bash "$FIX_REPO/bin/setup-vault.sh" "$V4" --yes >/dev/null 2>&1
row="$(doctor_row "$V4")"
printf '%s' "$row" | grep -q "1 tracked" || fail "doctor did not report the file committed earlier: $row"
[ -n "$(git -C "$V4" ls-files .vault-meta/.wiki-lock.meta)" ] || fail "the scaffold must not untrack files itself"

echo "ok - machine-local vault state is ignored by a scaffolded vault"
