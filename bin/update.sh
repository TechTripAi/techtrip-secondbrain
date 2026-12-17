#!/usr/bin/env bash
# techtrip-secondbrain — update an existing second brain in place.
#
# Brings a machine that already ran the bootstrapper up to current:
#   1. Refresh the TechTrip-AI-plugins catalog (serves techtrip-secondbrain + claude-obsidian).
#   2. Update both Claude Code plugins to their latest versions.
#   3. Re-run the idempotent vault scaffold so new community plugins get added
#      (pinned tag, verified by sha256) and ones older than the pin are offered
#      an upgrade. A plugin the user updated in Obsidian is newer than the pin
#      and is left alone; nothing here downgrades.
#   4. Re-run setup-harnesses.sh so cross-harness skill symlinks re-point at the
#      newly installed plugin versions (they go stale on version-dir changes).
#   5. Offer to prune permission rules in settings.local.json stranded by the
#      plugin updates (they embed versioned plugin-cache paths; see
#      prune-permissions.sh — confirm-gated, backs up first).
#   6. Check the vault for armed DragonScale addressing (claude-obsidian's
#      opt-in Mechanism 2 — feature-detected from vault files, hazardous under
#      the two-machine git model) and offer to disarm it (default-no, backed
#      up; see disarm-dragonscale.sh).
#   7. Warn if the vault still has a legacy .stignore (Syncthing support was
#      removed in 0.2.0) and point at setup-sync.sh to clean it up. We never
#      touch the Syncthing install itself — it's external software.
#   8. Doctor the result.
#
# Does NOT rewrite content notes, git history, MCP key, or optional-feature
# choices. setup-vault may surgically migrate techtrip-secondbrain-owned meta
# workflow/template artifacts while preserving unrelated customizations.
# Community-plugin downloads stay pinned + hash-verified (see scripts/
# install-obsidian-plugin.sh). Restart Claude Code afterward to load new
# plugin/skill/hook versions.
#
# Idempotent + interactive.
# Usage: bash bin/update.sh [/path/to/vault] [--yes] [--dry-run]
set -euo pipefail
BIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$BIN_DIR/../scripts/common.sh"
parse_common_flags "$@"; set -- ${TSB_ARGS[@]+"${TSB_ARGS[@]}"}
require_macos

VAULT="$(default_vault_path "${1:-}")"
step "Update techtrip-secondbrain"
info "Vault: $VAULT"

have_cmd claude || die "claude CLI not found — install Claude Code first."

# ── 1. Refresh marketplaces ──────────────────────────────────────────────────
step "Refresh marketplaces"
if confirm "Refresh Claude Code marketplaces (pull latest plugin listings)?"; then
  run "Updating all marketplaces" -- claude plugin marketplace update || \
    warn "Marketplace refresh reported an issue (continuing)."
else
  info "Skipped marketplace refresh."
fi

# ── 2. Update the Claude Code plugins ────────────────────────────────────────
# Update this plugin. claude-obsidian is handled separately below: a bare
# `claude plugin update claude-obsidian` only refreshes it within whatever
# marketplace it's currently on, so it can never migrate an upstream
# (AgriciDaniel) install over to TechTripAi's maintained fork. Only
# setup-claude-obsidian.sh has that migrate-or-install logic, so delegate to it.
step "Update Claude Code plugins"
plist="$(claude plugin list 2>/dev/null || true)"
# Which `claude plugin update` spec works depends on the CLI version (older
# needs `name@marketplace`, newer needs the bare name) — plugin_update tries
# both. Read the exact spec off the list.
SELF_SLUG="$(printf '%s' "$plist" | grep -oE 'techtrip-secondbrain@[A-Za-z0-9._-]+' | head -1 || true)"
if [ -n "$SELF_SLUG" ]; then
  if confirm "Update $SELF_SLUG (this plugin) to the latest version?"; then
    run "Updating $SELF_SLUG (this plugin)" -- plugin_update "$SELF_SLUG" || \
      warn "Update for $SELF_SLUG (this plugin) reported an issue (continuing)."
  else info "Skipped techtrip-secondbrain (this plugin)."; fi
else
  warn "techtrip-secondbrain (this plugin) not installed — skipping (run the /secondbrain setup to install it)."
fi

step "Update claude-obsidian (by AgriciDaniel — installed from TechTrip's maintained fork)"
run "Checking claude-obsidian install / migrating to the fork if needed" -- \
  bash "$BIN_DIR/setup-claude-obsidian.sh"

# ── 3. Check community plugins via the idempotent scaffold ────────────────────
step "Check community plugins"
if [ -d "$VAULT" ]; then
  info "Re-running setup-vault.sh: missing community plugins are installed at this"
  info "manifest's pinned tags (sha256-verified), older ones are offered an upgrade,"
  info "and plugins you updated in Obsidian are left alone. Existing notes untouched."
  if confirm "Re-run the vault scaffold against '$VAULT'?"; then
    run "Refreshing vault plugins" -- bash "$BIN_DIR/setup-vault.sh" "$VAULT"
  else info "Skipped vault refresh."; fi
else
  warn "Vault not found at $VAULT — skipping the plugin check. Pass the right path:"
  warn "  bash bin/update.sh /path/to/vault"
fi

# ── 4. Reconcile MCP registration without rotating the vault key ─────────────
step "Reconcile Obsidian MCP registration"
if [ -d "$VAULT" ]; then
  run "Checking pinned MCP command + key registration" -- bash "$BIN_DIR/setup-mcp.sh" "$VAULT" || \
    warn "setup-mcp.sh reported an issue; its transaction restores the previous registration on failure."
fi

# ── 5. Re-point cross-harness skill links ────────────────────────────────────
# Skill symlinks in ~/.agents/skills (and ~/.codex/skills) point at versioned
# plugin-cache dirs, so a plugin update strands them. Only refresh when the
# machine-level links already exist — update never introduces new surface area.
step "Refresh cross-harness skill links"
if [ -d "$HOME/.agents/skills" ] || [ -d "$HOME/.codex/skills" ]; then
  run "Re-pointing skill symlinks at the updated plugins" -- \
    bash "$BIN_DIR/setup-harnesses.sh" "$VAULT" || \
    warn "setup-harnesses.sh reported an issue (continuing)."
else
  info "Cross-harness links not set up on this machine — skipping."
  info "(Enable any time: bash bin/setup-harnesses.sh)"
fi

# ── 6. Prune permission rules stranded by the updates ────────────────────────
# Approved rules in settings.local.json embed versioned plugin-cache paths, so
# the plugin updates above just stranded any rules pinned to the old version
# dirs. prune-permissions.sh is confirm-gated, backs each file up first, and
# only removes provably dead rules.
step "Prune dead plugin-cache permission rules"
run "Checking settings.local.json for rules stranded by the update" -- \
  bash "$BIN_DIR/prune-permissions.sh" "$VAULT" || \
  warn "prune-permissions.sh reported an issue (continuing)."

# ── 7. DragonScale addressing armed in the vault? ─────────────────────────────
# claude-obsidian's opt-in Mechanism 2 is feature-detected from vault files, so
# a vault that ever got the upstream scripts copied in silently assigns
# address: fields from a machine-locally-locked counter — duplicate-address and
# merge-conflict bait under this project's two-machine git model, and out of
# scope here (see README). disarm-dragonscale.sh is confirm-gated (default-no,
# someone may want DragonScale), backs up first, and no-ops when nothing is
# armed.
step "DragonScale addressing check"
run "Checking the vault for armed DragonScale addressing" -- \
  bash "$BIN_DIR/disarm-dragonscale.sh" "$VAULT" || \
  warn "disarm-dragonscale.sh reported an issue (continuing)."

# ── 8. Legacy Syncthing (removed in 0.2.0) ────────────────────────────────────
# Syncthing support was dropped. Only flag the vault-side leftover we created
# (.stignore); the Syncthing install itself is external software the user may
# use for other purposes — never stop or uninstall it.
if [ -f "$VAULT/.stignore" ]; then
  step "Legacy Syncthing config detected"
  warn "Syncthing support was removed in 0.2.0 — git is the only sync path."
  info "The vault still has the .stignore an earlier release wrote. Clean it up:"
  info "  bash bin/setup-sync.sh $VAULT"
fi

# ── 9. Doctor ────────────────────────────────────────────────────────────────
step "Post-update health check"
run "Running doctor" -- bash "$BIN_DIR/doctor.sh" "$VAULT" || true

step "Update complete"
info "Restart Claude Code (or /reload-plugins + /reload-skills) to load the new"
info "plugin, skill, and hook versions."
info "To add optional features (YouTube / NotebookLM): bin/setup-features.sh"
info "Doctor already ran above — nothing more to check now. It's read-only and"
info "worth re-running periodically: bin/doctor.sh (or /secondbrain-doctor)."
