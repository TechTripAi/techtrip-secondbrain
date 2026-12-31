#!/usr/bin/env bash
# techtrip-secondbrain — scaffold a generic LLM Wiki vault.
#   1. resolve/create the vault dir
#   2. run claude-obsidian's own bin/setup-vault.sh (if the plugin is installed)
#   3. install + enable the community plugins from manifest.json
#   4. seed our own starter canvas
# Idempotent + interactive.
# Usage: bash bin/setup-vault.sh [/path/to/vault] [--yes] [--dry-run]
set -euo pipefail
SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../scripts" && pwd)"
source "$SCRIPTS_DIR/common.sh"
parse_common_flags "$@"; set -- ${TSB_ARGS[@]+"${TSB_ARGS[@]}"}
require_macos

VAULT="$(default_vault_path "${1:-}")"
step "Scaffold vault"
info "Vault path: $VAULT"
if ! confirm "Create / use the vault at '$VAULT' ?"; then
  die "Aborted. Re-run with an explicit path: bin/setup-vault.sh /path/to/vault"
fi
run "Create vault directory" -- mkdir -p "$VAULT/.obsidian"
save_vault_path "$VAULT"

# Machine-local runtime state (locks, the transport snapshot, caches, the hook
# log) stays out of the vault's git history. Runs before setup-sync.sh's first
# commit. Only lines the .gitignore lacks are added; nothing already there is
# changed, and a file that is already committed is left for the user to untrack
# (doctor reports it).
MISSING_IGNORES="$(vault_gitignore_missing "$VAULT")"
if [ -z "$MISSING_IGNORES" ]; then
  ok ".gitignore already keeps machine-local vault state out of git"
elif [ "$TSB_DRY_RUN" = "1" ]; then
  info "[dry-run] would add $(printf '%s\n' "$MISSING_IGNORES" | wc -l | tr -d ' ') machine-local path(s) to $VAULT/.gitignore"
else
  run "Add machine-local paths to vault .gitignore" -- node -e '
    const fs=require("fs"),[f,add]=process.argv.slice(1);
    let cur=""; try{cur=fs.readFileSync(f,"utf8")}catch(e){}
    const sep=cur&&!cur.endsWith("\n")?"\n":"";
    const head=cur.includes("# Machine-local vault state")?"":"# Machine-local vault state (techtrip-secondbrain): differs per machine, never commit\n";
    fs.writeFileSync(f,cur+sep+head+add+"\n");
  ' "$VAULT/.gitignore" "$MISSING_IGNORES"
  ok "Machine-local vault state is ignored by git (.gitignore)"
fi

# Stable signature consumed by claude-obsidian 1.9.5's trusted machine-global
# hook dispatcher. It is content-free, portable, and never overwritten.
VAULT_MARKER="$VAULT/.vault-meta/claude-obsidian-vault.json"
if [ ! -e "$VAULT_MARKER" ]; then
  if [ "$TSB_DRY_RUN" = "1" ]; then
    info "[dry-run] would seed $VAULT_MARKER"
  else
    run "Create vault metadata directory" -- mkdir -p "$VAULT/.vault-meta"
    run "Seed claude-obsidian vault signature" -- node -e '
      require("fs").writeFileSync(process.argv[1],
        JSON.stringify({schema:1,kind:"claude-obsidian-vault"},null,2)+"\n")
    ' "$VAULT_MARKER"
  fi
fi

# Lint configuration for claude-obsidian 1.9.7+'s deterministic engine
# (scripts/wiki-lint.py). The Obsidian Templates folder is excluded: its pages
# share basenames with every stamped project (project.md, thesis.md, ...), so
# left in scope they make each in-project wikilink ambiguous. Existence-guarded:
# a user-edited lint config is never overwritten.
LINT_CONFIG="$VAULT/.vault-meta/lint-allowlist.json"
if [ ! -e "$LINT_CONFIG" ]; then
  if [ "$TSB_DRY_RUN" = "1" ]; then
    info "[dry-run] would seed $LINT_CONFIG"
  else
    run "Create vault metadata directory" -- mkdir -p "$VAULT/.vault-meta"
    run "Seed wiki-lint config (exclude wiki/meta/templates)" -- node -e '
      require("fs").writeFileSync(process.argv[1],
        JSON.stringify({exclude:["wiki/meta/templates/*"],dangling_links:[]},null,2)+"\n")
    ' "$LINT_CONFIG"
  fi
fi

# ── 1. Delegate base scaffold to claude-obsidian's own setup-vault.sh ─────────
# claude-obsidian is by AgriciDaniel (MIT): https://github.com/AgriciDaniel/claude-obsidian
step "Base scaffold (claude-obsidian, by AgriciDaniel)"
if co_setup="$(find_claude_obsidian_setup)"; then
  info "Using $co_setup"
  run "Running claude-obsidian setup-vault.sh" -- bash "$co_setup" "$VAULT"
  ok "Base .obsidian config + wiki/ tree created by claude-obsidian"
else
  warn "claude-obsidian plugin not found — creating a minimal wiki/ tree ourselves."
  warn "Install it first (bin/setup-claude-obsidian.sh) for the full scaffold + hooks."
  run "Create minimal wiki dirs" -- mkdir -p \
    "$VAULT/wiki/concepts" "$VAULT/wiki/entities" "$VAULT/wiki/sources" \
    "$VAULT/wiki/meta" "$VAULT/.raw" "$VAULT/_templates"
fi

# ── 2. Install community plugins from the manifest ───────────────────────────
step "Community plugins"
# A plugin that fails (offline, a moved release) must not stop the scaffold:
# update.sh runs this script and still has the MCP registration to reconcile.
# The failures are collected and reported at the end instead.
FAILED_PLUGINS=""
while IFS=$'\t' read -r id repo tag; do
  [ -n "$id" ] || continue
  if [ -z "$repo" ]; then warn "$id has no repo in manifest; skipping"; continue; fi
  if ! bash "$SCRIPTS_DIR/install-obsidian-plugin.sh" "$VAULT" "$id" "$repo" "${tag:-latest}"; then
    warn "Could not install $id (continuing)"
    FAILED_PLUGINS="${FAILED_PLUGINS:+$FAILED_PLUGINS, }$id"
  fi
done < <(manifest_get 'm.obsidianPlugins.map(p=>[p.id,p.repo||"",p.tag||""].join("\t")).join("\n")')

# ── 3. Seed our own starter canvas (never AgriciDaniel content) ──────────────
step "Starter content"
STARTER="$REPO_ROOT/assets/canvases/starter.canvas"
if [ -f "$STARTER" ]; then
  run "Copy starter canvas" -- cp -n "$STARTER" "$VAULT/wiki/canvases-starter.canvas" 2>/dev/null || true
  ok "Starter canvas seeded (wiki/canvases-starter.canvas)"
fi

# Origination scaffold (for the new-idea skill + Obsidian Templates plugin):
# workflow page + project templates. Existence-guarded — never clobbers user edits.
ORIG_ASSETS="$REPO_ROOT/assets/vault/wiki/meta"
if [ -d "$ORIG_ASSETS" ]; then
  run "Create wiki/meta + wiki/projects dirs" -- mkdir -p "$VAULT/wiki/meta/templates" "$VAULT/wiki/projects"
  if [ ! -e "$VAULT/wiki/meta/origination-workflow.md" ]; then
    run "Seed origination workflow page" -- cp "$ORIG_ASSETS/origination-workflow.md" "$VAULT/wiki/meta/origination-workflow.md"
  fi
  if [ ! -d "$VAULT/wiki/meta/templates/origination-project" ]; then
    run "Seed origination-project templates" -- cp -R "$ORIG_ASSETS/templates/origination-project" "$VAULT/wiki/meta/templates/origination-project"
  fi
  # Existing vault-local templates/workflows are user-editable, so never
  # replace them wholesale. This migration adds only the metadata-v1 invariant
  # using stable anchors and warns if a customized workflow cannot be patched.
  bash "$SCRIPTS_DIR/migrate-origination-metadata.sh" "$VAULT"
  ok "Origination scaffold present (wiki/meta/origination-workflow.md + templates) — used by /new-idea"
fi

if [ -n "$FAILED_PLUGINS" ]; then
  step "Vault scaffold incomplete"
  warn "Vault scaffolded at $VAULT, but community plugins were not installed: $FAILED_PLUGINS"
  warn "See the errors above, then re-run this script; it only installs what is missing."
else
  step "Vault scaffold complete"
  ok "Vault ready at: $VAULT"
fi
info "Next: bin/setup-mcp.sh (wire the Obsidian MCP server) then bin/setup-sync.sh."
info "Then open the vault in Obsidian, enable community plugins if prompted, and run /wiki in Claude Code to scaffold content."
