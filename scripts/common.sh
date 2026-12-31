#!/usr/bin/env bash
# techtrip-secondbrain — shared helpers sourced by every bin/ and scripts/ file.
# Not meant to be executed directly.

# ── Strictness (callers may already set these; harmless to repeat) ────────────
set -o pipefail

# ── Paths ─────────────────────────────────────────────────────────────────────
# REPO_ROOT = the techtrip-secondbrain checkout (one level up from scripts/).
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$COMMON_DIR/.." && pwd)"
export MANIFEST="${MANIFEST:-$REPO_ROOT/manifest.json}"

# ── Flags (env-overridable; parsed by parse_common_flags) ────────────────────
# Exported so child scripts (e.g. install-obsidian-plugin.sh spawned by
# setup-vault.sh) inherit dry-run / assume-yes. `export` persists across the
# later assignments in parse_common_flags.
export TSB_DRY_RUN="${TSB_DRY_RUN:-0}"      # 1 = print actions, mutate nothing
export TSB_ASSUME_YES="${TSB_ASSUME_YES:-0}" # 1 = auto-confirm every prompt
# Relayed typed-phrase consent (see confirm_phrase). NOT exported on purpose:
# consent given to one script must not leak into child scripts it spawns —
# export -n strips the attribute even when the value arrived via the env.
TSB_ACK_PHRASE="${TSB_ACK_PHRASE:-}"
export -n TSB_ACK_PHRASE

# Parse --dry-run / --yes / -y / --ack out of "$@"; leaves other args untouched
# via the TSB_ARGS array. `--` ends flag parsing (an arg literally named
# --dry-run is then kept as an arg). Usage:
#   parse_common_flags "$@"; set -- ${TSB_ARGS[@]+"${TSB_ARGS[@]}"}
# (The ${arr[@]+...} idiom expands to *nothing* when the array is empty; the
# older "${TSB_ARGS[@]:-}" injected one phantom empty positional.)
#
# --ack "<phrase>" carries a typed-phrase consent (see confirm_phrase) into
# no-TTY runs. Deliberately NOT exported: consent for one script must not
# leak into the child scripts it spawns.
parse_common_flags() {
  TSB_ARGS=()
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --dry-run) TSB_DRY_RUN=1 ;;
      --yes|-y)  TSB_ASSUME_YES=1 ;;
      --ack)     [ "$#" -ge 2 ] || die "--ack needs the consent phrase as its next argument"
                 TSB_ACK_PHRASE="$2"; shift ;;
      --ack=*)   TSB_ACK_PHRASE="${1#--ack=}" ;;
      --)        shift; TSB_ARGS+=("$@"); break ;;
      *)         TSB_ARGS+=("$1") ;;
    esac
    shift
  done
}

# ── Colored logging (auto-disabled when not a TTY) ───────────────────────────
if [ -t 1 ]; then
  _C_RESET=$'\033[0m'; _C_DIM=$'\033[2m'; _C_RED=$'\033[31m'
  _C_GRN=$'\033[32m'; _C_YEL=$'\033[33m'; _C_BLU=$'\033[34m'; _C_BLD=$'\033[1m'
else
  _C_RESET=""; _C_DIM=""; _C_RED=""; _C_GRN=""; _C_YEL=""; _C_BLU=""; _C_BLD=""
fi

step() { printf '\n%s==>%s %s%s%s\n' "$_C_BLU" "$_C_RESET" "$_C_BLD" "$*" "$_C_RESET"; }
info() { printf '%s   %s\n' "$_C_DIM" "$*$_C_RESET"; }
ok()   { printf '%s  ✓%s %s\n' "$_C_GRN" "$_C_RESET" "$*"; }
warn() { printf '%s  !%s %s\n' "$_C_YEL" "$_C_RESET" "$*" >&2; }
err()  { printf '%s  ✗%s %s\n' "$_C_RED" "$_C_RESET" "$*" >&2; }
die()  { err "$*"; exit 1; }

# ── Guards ───────────────────────────────────────────────────────────────────
require_macos() {
  [ "$(uname -s)" = "Darwin" ] || die "techtrip-secondbrain MVP supports macOS only (found $(uname -s))."
}

have_cmd() { command -v "$1" >/dev/null 2>&1; }

# ── Version floors (manifest binaries[].minVersion) ──────────────────────────
# cmd_version <cmd>: print the installed "X.Y[.Z]" for a binary, or nothing.
# python3 is probed through the interpreter itself (its --version banner is
# "Python 3.9.6", fine, but the sys.version_info path is exact and survives
# vendor banners); everything else takes the first X.Y[.Z] in `--version`.
cmd_version() {
  local cmd="$1"
  have_cmd "$cmd" || return 1
  case "$cmd" in
    python3|python)
      # Without the Xcode Command Line Tools, /usr/bin/python3 is a stub that pops
      # the xcode-select install dialog when run. Skip the probe in that case; the
      # empty result reads as "version unreadable", which is reported as outdated.
      if [ "$(command -v "$cmd")" = "/usr/bin/$cmd" ] && ! xcode-select -p >/dev/null 2>&1; then return 1; fi
      "$cmd" -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null ;;
    *) "$cmd" --version 2>&1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1 ;;
  esac
}
# version_ge <have> <min>: numeric component compare ("3.15.2" >= "3.11" → 0).
version_ge() {
  local have="$1" min="$2" i h m
  local -a H M
  IFS=. read -r -a H <<<"$have"; IFS=. read -r -a M <<<"$min"
  for i in 0 1 2; do
    h="${H[$i]:-0}"; m="${M[$i]:-0}"
    case "$h$m" in *[!0-9]*) return 1 ;; esac
    if [ "$h" -gt "$m" ]; then return 0; fi
    if [ "$h" -lt "$m" ]; then return 1; fi
  done
  return 0
}
# have_version_label: "v3.9.6" or "version unreadable" from the last probe.
have_version_label() { if [ -n "${TSB_HAVE_VERSION:-}" ]; then printf 'v%s' "$TSB_HAVE_VERSION"; else printf 'version unreadable'; fi; }
# binary_version_ok <cmd> <min>: 0 when present and (no floor or at/above it).
# Sets TSB_HAVE_VERSION for callers that want to print it.
binary_version_ok() {
  local cmd="$1" min="${2:-}"
  TSB_HAVE_VERSION=""
  have_cmd "$cmd" || return 1
  [ -n "$min" ] || return 0
  TSB_HAVE_VERSION="$(cmd_version "$cmd" || true)"
  [ -n "$TSB_HAVE_VERSION" ] || return 1
  version_ge "$TSB_HAVE_VERSION" "$min"
}

# ── Cross-script state: remember the chosen vault path ───────────────────────
# NOTE: hooks/doctor-reminder.sh reimplements the state-dir path and the
# load_vault_path read-back validation (it deliberately doesn't source this
# file — session-start hot path). If the state format changes, update it too.
TSB_STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/techtrip-secondbrain"
TSB_VAULT_FILE="$TSB_STATE_DIR/vault-path"

save_vault_path() {
  [ "$TSB_DRY_RUN" = "1" ] && return 0
  mkdir -p "$TSB_STATE_DIR"; printf '%s\n' "$1" > "$TSB_VAULT_FILE"
}
# Echoes the last saved vault path (empty if none). The state file is
# validated on read-back — it must be a single absolute path — so a corrupted
# or tampered file can't silently redirect later mutations.
load_vault_path() {
  local saved
  [ -f "$TSB_VAULT_FILE" ] || return 0
  saved="$(head -n1 "$TSB_VAULT_FILE" 2>/dev/null)"
  case "$saved" in
    /*) printf '%s' "$saved" ;;
    "") ;;
    *)  warn "Ignoring invalid saved vault path in $TSB_VAULT_FILE (not absolute)." ;;
  esac
}

# Resolve a vault path from: $1 (explicit) → saved state → default ~/LLM-Wiki.
default_vault_path() {
  local explicit="${1:-}" saved
  if [ -n "$explicit" ]; then printf '%s' "$explicit"; return; fi
  saved="$(load_vault_path)"
  if [ -n "$saved" ]; then printf '%s' "$saved"; return; fi
  printf '%s' "$HOME/LLM-Wiki"
}

# vault_gitignore_missing <vault>: print the manifest's vaultGitignore lines that
# the vault's .gitignore does not have yet, one per line (nothing when complete).
# Shared by setup-vault.sh (adds them) and doctor.sh (reports them).
vault_gitignore_missing() {
  TSB_GITIGNORE="$1/.gitignore" manifest_get '(()=>{
    let have=[];
    try{have=fs.readFileSync(process.env.TSB_GITIGNORE,"utf8").split(/\r?\n/).map(l=>l.trim())}catch(e){}
    return (m.vaultGitignore||[]).filter(l=>!have.includes(l)).join("\n");
  })()'
}

# Locate the installed claude-obsidian plugin's bin/setup-vault.sh (newest version).
find_claude_obsidian_setup() {
  local hit
  hit="$(ls -1d "$HOME"/.claude/plugins/cache/*/claude-obsidian/*/bin/setup-vault.sh 2>/dev/null | sort -V | tail -1)"
  [ -n "$hit" ] && printf '%s' "$hit" || return 1
}

# Echo the installed claude-obsidian version (the version dir under the plugin cache).
# claude-obsidian is by AgriciDaniel: https://github.com/AgriciDaniel/claude-obsidian
claude_obsidian_installed_version() {
  local dir
  dir="$(ls -1d "$HOME"/.claude/plugins/cache/*/claude-obsidian/*/ 2>/dev/null | sort -V | tail -1)"
  [ -n "$dir" ] && basename "$dir" || return 1
}

# ── Dead plugin-cache permission rules (report-only detector) ─────────────────
# Claude Code saves approved permission rules into settings.local.json with the
# versioned plugin-cache path baked in (…/plugins/cache/<mp>/<plugin>/<ver>/…).
# Every plugin update moves that root, stranding the old rules: they can never
# match a command again, the user gets re-prompted, and Claude's built-in
# /doctor flags them as invalid. A rule is dead when its glob-free cache path's
# version dir is missing OR superseded by a newer installed version (old dirs
# can linger in the cache after an update). Glob rules (…/cache/**) and rules
# whose version is still the newest are left alone.
# Echoes one "<list>\t<rule>" line per dead rule (list = allow|deny|ask).
stale_permission_rules() {  # <settings.local.json>
  local f="$1"
  [ -f "$f" ] || return 0
  have_cmd node || return 0
  node -e '
    const fs=require("fs");
    let j;try{j=JSON.parse(fs.readFileSync(process.argv[1],"utf8"))}catch(e){process.exit(0)}
    const p=(j&&j.permissions)||{};
    const marker=".claude/plugins/cache/";
    // Path chars stop at whitespace, parens, or any quote (0022/0027/0060 =
    // double quote / single quote / backtick — escaped so this survives the
    // bash single-quoted heredoc-style embedding).
    const stop="\\u0022\\u0027\\u0060\\s()";
    const re=new RegExp("/[^"+stop+"]*\\.claude/plugins/cache/[^"+stop+"]+","g");
    const newest=(dir)=>{ // newest version-dir name under <cache>/<mp>/<plugin>, or ""
      try{
        const v=fs.readdirSync(dir,{withFileTypes:true}).filter(d=>d.isDirectory()).map(d=>d.name);
        return v.sort((a,b)=>a.localeCompare(b,undefined,{numeric:true})).pop()||"";
      }catch(e){return ""}
    };
    for(const list of ["allow","deny","ask"]){
      const rules=Array.isArray(p[list])?p[list]:[];
      const seen=new Set();
      for(const rule of rules){
        if(typeof rule!=="string"||seen.has(rule))continue;
        seen.add(rule);
        let dead=false;
        for(const m of rule.match(re)||[]){
          const base=m.slice(0,m.indexOf(marker)+marker.length);
          const segs=m.slice(base.length).split("/");
          if(segs.length<3)continue;                    // no version segment
          const [mp,plug,ver]=segs;
          if([mp,plug,ver].some(s=>s.includes("*")))continue; // glob — leave alone
          if(!fs.existsSync(base+[mp,plug,ver].join("/"))){dead=true;break}
          const top=newest(base+mp+"/"+plug);
          if(top&&top!==ver){dead=true;break}           // superseded version
        }
        if(dead)console.log(list+"\t"+rule);
      }
    }
  ' "$f" 2>/dev/null
}

# ── Action wrapper: honors --dry-run, prints intent ──────────────────────────
# Usage: run <human description> -- <command...>
# The dry-run echo redacts values of KEY=/TOKEN=/SECRET=/PASSWORD= args so a
# pasted --dry-run transcript never leaks a credential.
run() {
  local desc="$1"; shift
  [ "$1" = "--" ] && shift
  if [ "$TSB_DRY_RUN" = "1" ]; then
    local shown=() a
    for a in "$@"; do
      case "$a" in
        *KEY=*|*TOKEN=*|*SECRET=*|*PASSWORD=*) shown+=("${a%%=*}=<redacted>") ;;
        *) shown+=("$a") ;;
      esac
    done
    printf '%s  [dry-run]%s %s\n' "$_C_YEL" "$_C_RESET" "$desc"
    printf '%s            $ %s%s\n' "$_C_DIM" "${shown[*]}" "$_C_RESET"
    return 0
  fi
  info "$desc"
  "$@"
}

# Update an installed Claude Code plugin, tolerating both CLI syntaxes: older
# CLIs (≤2.1.x) require the full name@marketplace spec and fail a bare name
# with "Plugin not found"; newer CLIs take the bare name and reject the @ form
# ("marketplace not found"). Try the given spec first, then the other form.
plugin_update() {
  local spec="$1" bare="${1%%@*}"
  if claude plugin update "$spec"; then return 0; fi
  [ "$bare" != "$spec" ] && claude plugin update "$bare"
}

# ── Interactive confirm gate ─────────────────────────────────────────────────
# Usage: confirm "Install Obsidian?" && do_it
# Returns 0 (yes) / 1 (no). Auto-yes under --yes; auto-yes-preview under --dry-run.
confirm() {
  local prompt="$1"
  if [ "$TSB_ASSUME_YES" = "1" ] || [ "$TSB_DRY_RUN" = "1" ]; then
    printf '%s  ?%s %s %s[auto-yes]%s\n' "$_C_BLU" "$_C_RESET" "$prompt" "$_C_DIM" "$_C_RESET"
    return 0
  fi
  # Only y/yes, n/no, or Enter (= the N default) are accepted; anything else
  # re-prompts. A stray keypress must never silently answer a consent question.
  local reply
  while :; do
    printf '%s  ?%s %s [y/N] ' "$_C_BLU" "$_C_RESET" "$prompt"
    if ! read -r reply </dev/tty 2>/dev/null; then
      warn "No TTY to ask on — declining. Pass --yes to auto-confirm."
      return 1
    fi
    case "$reply" in
      [yY]|[yY][eE][sS]) return 0 ;;
      ""|[nN]|[nN][oO])  return 1 ;;
      *) info "Please answer y or n." ;;
    esac
  done
}

# Default-YES variant: Enter accepts, only an explicit n/no declines. Reserve for
# (a) low-risk "freebie" installs (no daemon, no credentials, no data egress) and
# (b) provably-safe cleanups whose worst case is a re-prompt or re-run (e.g.
# prune-permissions.sh removing dead rules, backed up first) — anything
# needing real consent keeps the default-no confirm above.
confirm_yes() {
  local prompt="$1"
  if [ "$TSB_ASSUME_YES" = "1" ] || [ "$TSB_DRY_RUN" = "1" ]; then
    printf '%s  ?%s %s %s[auto-yes]%s\n' "$_C_BLU" "$_C_RESET" "$prompt" "$_C_DIM" "$_C_RESET"
    return 0
  fi
  # Only y/yes, n/no, or Enter (= the Y default) are accepted; anything else
  # re-prompts. Default-yes applies only to a real Enter keypress. A failed
  # read (no TTY: cron/CI/headless agent) must NOT consent on the user's behalf.
  local reply
  while :; do
    printf '%s  ?%s %s [Y/n] ' "$_C_BLU" "$_C_RESET" "$prompt"
    if ! read -r reply </dev/tty 2>/dev/null; then
      warn "No TTY to ask on — declining. Pass --yes to auto-confirm."
      return 1
    fi
    case "$reply" in
      ""|[yY]|[yY][eE][sS]) return 0 ;;
      [nN]|[nN][oO])        return 1 ;;
      *) info "Please answer y or n." ;;
    esac
  done
}

# ── Typed-phrase acknowledgment for destructive actions ──────────────────────
# Stronger than confirm(): the user must TYPE the exact phrase, so a stray
# Enter or buffered keystroke can never authorize a destructive step (vault
# reset, uninstall). Reserve for actions that delete or displace user data;
# ordinary installs keep confirm()/confirm_yes().
# Usage: confirm_phrase "reset my vault" "About to empty $VAULT" && do_it
# --yes bypasses (it is itself explicit consent for an unattended run — the
# golden rule already restricts it to when the user asked for that). --dry-run
# bypasses (nothing mutates). No TTY = decline, never consent on the user's behalf.
#
# No-TTY runs (Claude Code Bash tool, hooks, CI) can relay consent with
# --ack "<phrase>" (or TSB_ACK_PHRASE): the user types the phrase in chat, the
# agent passes it through verbatim. It must match this call's phrase exactly —
# a wrong/stale phrase falls through to the TTY prompt (declining when there
# is none) — and it is one-shot, so it can never authorize a second gate.
confirm_phrase() {
  local phrase="$1" prompt="$2"
  if [ "$TSB_ASSUME_YES" = "1" ] || [ "$TSB_DRY_RUN" = "1" ]; then
    printf '%s  ?%s %s %s[auto-ack: "%s"]%s\n' "$_C_BLU" "$_C_RESET" "$prompt" "$_C_DIM" "$phrase" "$_C_RESET"
    return 0
  fi
  if [ "${TSB_ACK_PHRASE:-}" = "$phrase" ] && [ -n "$phrase" ]; then
    TSB_ACK_PHRASE=""
    printf '%s  ?%s %s %s[ack relayed via --ack: "%s"]%s\n' "$_C_BLU" "$_C_RESET" "$prompt" "$_C_DIM" "$phrase" "$_C_RESET"
    return 0
  fi
  local reply
  printf '%s  ?%s %s\n' "$_C_BLU" "$_C_RESET" "$prompt"
  printf '%s    Type%s "%s" %sto proceed (anything else aborts):%s ' \
    "$_C_DIM" "$_C_RESET$_C_BLD" "$phrase" "$_C_RESET$_C_DIM" "$_C_RESET"
  if ! read -r reply </dev/tty 2>/dev/null; then
    warn "No TTY to ask on — declining. Re-run with --ack \"$phrase\" to relay typed consent (or --yes)."
    return 1
  fi
  if [ "$reply" = "$phrase" ]; then return 0; fi
  info "Phrase did not match — aborting."
  return 1
}

# ── Probe spec resolver for offer_install ────────────────────────────────────
# "cmd:<binary>" → command lookup ('hash -r' first: a just-installed binary
# must not be masked by bash's stale command-hash); "cmdver:<binary>:<X.Y>" →
# command lookup plus a version floor (an upgrade that leaves an older binary
# first on PATH must not pass); "path:<abs path>" → existence check (so a
# DMG-installed app passes, not just the brew cask).
_probe_ok() {
  local spec rest
  case "$1" in
    cmd:*)  hash -r 2>/dev/null; have_cmd "${1#cmd:}" ;;
    cmdver:*)
      hash -r 2>/dev/null
      rest="${1#cmdver:}"
      binary_version_ok "${rest%%:*}" "${rest#*:}" ;;
    path:*) [ -e "${1#path:}" ] ;;
    *)      die "unknown probe spec: $1" ;;
  esac
}

# For a cmdver: probe that still fails after an install, name the usual cause:
# an older binary earlier on PATH (macOS /usr/bin/python3 ahead of Homebrew's),
# or Homebrew's copy already installed but old (then `brew install` is a no-op).
_probe_path_hint() {
  case "$1" in
    cmdver:*)
      local rest="${1#cmdver:}" cmd found
      cmd="${rest%%:*}"; found="$(command -v "$cmd" 2>/dev/null || echo "not on PATH")"
      warn "\`command -v $cmd\` resolves to $found (v${TSB_HAVE_VERSION:-unreadable}); the floor is ${rest#*:}."
      warn "If Homebrew's bin (\`brew --prefix\`/bin) is behind /usr/bin on PATH, move it ahead and open a new shell."
      warn "If Homebrew already has an older $cmd, upgrade it: brew upgrade ${cmd%3}" ;;
  esac
}

# ── Instruct-then-offer gate for EXTERNAL software ───────────────────────────
# External software (brew/uv installs, app casks) is never installed behind a
# bare yes/no: the exact native command is always printed first, then the user
# chooses run-for-me / self-install (pause + re-probe) / skip. Project-owned
# artifacts (pinned plugin downloads, MCP key, scaffolds, symlinks) keep
# confirm()/confirm_yes() — there is no meaningful self-install path for them.
#
# Usage: offer_install <label> <allowlist> <install-cmd-string> <probe-spec> [enter-default]
#   enter-default: "run"  — Enter runs the install (freebies / post-opt-in;
#                           replaces the old confirm_yes posture)
#                  "skip" — Enter skips (default; replaces the old default-N
#                           confirm posture)
# Returns 0 iff the probe passes on exit (already present / installed /
# self-installed); 1 if skipped or still missing. Never exits the script —
# the caller decides warn-vs-die and appends its feature-specific consequence.
# --yes auto-runs the install (skipping the offer); --dry-run previews it;
# no TTY declines with the command printed (never consents on the user's
# behalf). All mutation goes through manifest_argv + run.
offer_install() {
  local label="$1" allow="$2" install_str="$3" probe="$4" enter_default="${5:-skip}"
  if _probe_ok "$probe"; then
    ok "$label already installed"
    return 0
  fi
  if [ "$TSB_ASSUME_YES" = "1" ] || [ "$TSB_DRY_RUN" = "1" ]; then
    printf '%s  ?%s Install %s? %s[auto-yes]%s\n' "$_C_BLU" "$_C_RESET" "$label" "$_C_DIM" "$_C_RESET"
    manifest_argv "$allow" "$install_str"
    run "Installing $label" -- "${TSB_CMD_ARGV[@]}" || true
    [ "$TSB_DRY_RUN" = "1" ] && return 0
    if _probe_ok "$probe"; then ok "$label installed"; return 0; fi
    warn "$label still not detected after install (probe: $probe)."
    return 1
  fi
  info "$label is external software — it is never installed silently. The exact command:"
  printf '%s      $ %s%s\n' "$_C_BLD" "$install_str" "$_C_RESET"
  local choice pause prompt_opts
  if [ "$enter_default" = "run" ]; then
    prompt_opts="[R]un it for me / [s] I'll install it myself / [n] skip"
  else
    prompt_opts="[r] Run it for me / [s] I'll install it myself / [N] skip"
  fi
  while :; do
    printf '%s  ?%s Install %s — %s ' "$_C_BLU" "$_C_RESET" "$label" "$prompt_opts"
    if ! read -r choice </dev/tty 2>/dev/null; then
      printf '\n'
      warn "No TTY to ask on — not installing $label. Run the command above yourself,"
      warn "then re-run this step (it re-checks and continues), or pass --yes."
      return 1
    fi
    if [ -z "$choice" ]; then
      if [ "$enter_default" = "run" ]; then choice="r"; else choice="n"; fi
    fi
    case "$choice" in
      [rR])
        manifest_argv "$allow" "$install_str"
        run "Installing $label" -- "${TSB_CMD_ARGV[@]}" || true
        if _probe_ok "$probe"; then ok "$label installed"; return 0; fi
        warn "$label still not detected after install (probe: $probe)."
        _probe_path_hint "$probe"
        ;;
      [sS])
        info "Run it in another terminal:"
        printf '%s      $ %s%s\n' "$_C_BLD" "$install_str" "$_C_RESET"
        printf '%s  ?%s Press Enter once installed (or type "skip"): ' "$_C_BLU" "$_C_RESET"
        if ! read -r pause </dev/tty 2>/dev/null; then printf '\n'; pause="skip"; fi
        case "$pause" in [sS][kK][iI][pP]) pause="skip" ;; esac
        if [ "$pause" = "skip" ]; then
          warn "Skipped $label. bin/precheck.sh will flag it as missing; re-run /secondbrain to be offered it again."
          return 1
        fi
        if _probe_ok "$probe"; then ok "$label detected — continuing"; return 0; fi
        warn "Still can't find $label (probe: $probe). A fresh install may need a new"
        warn "shell for PATH changes — pick [s] again to re-check, [r] to run it here, or [n] to skip."
        _probe_path_hint "$probe"
        ;;
      [nN]|[nN][oO]|[sS][kK][iI][pP])
        warn "Skipped $label. bin/precheck.sh will flag it as missing; re-run /secondbrain to be offered it again."
        return 1
        ;;
      *) info "Please answer r, s, or n." ;;
    esac
  done
}

# ── Manifest command strings → argv (never `bash -c`) ────────────────────────
# manifest.json declares install/probe/login commands as strings ("brew install
# yt-dlp"). Executing those via a shell would turn the manifest into an
# arbitrary-code channel; instead split into argv with NO shell interpretation,
# reject metacharacters outright, and require an allowlisted first token.
# Usage: manifest_argv "brew uv" "$install"  → populates TSB_CMD_ARGV array.
manifest_argv() {
  local allow="$1" str="$2"
  case "$str" in
    *[\;\&\|\<\>\$\`\\\'\"]*|*'('*|*')'*|*$'\n'*)
      die "manifest command contains shell metacharacters — refusing: $str" ;;
  esac
  read -r -a TSB_CMD_ARGV <<<"$str"
  [ "${#TSB_CMD_ARGV[@]}" -gt 0 ] || die "manifest command is empty"
  case " $allow " in
    *" ${TSB_CMD_ARGV[0]} "*) ;;
    *) die "manifest command '$str' must start with one of: $allow" ;;
  esac
}

# ── manifest.json reader (node is a hard dependency of the whole system) ──────
# Usage: manifest_get '<js expression over the parsed object `m`>'
# e.g.   manifest_get 'm.obsidianPlugins.map(p=>p.id).join("\n")'
# SECURITY: the expression is evaluated as JS. Call sites MUST pass a literal,
# single-quoted expression — never interpolate a shell variable into it (that
# would be code injection). Pass dynamic values via env/argv instead.
manifest_get() {
  have_cmd node || die "node is required to read manifest.json (brew install node)."
  node -e '
    const fs = require("fs");
    let m;
    try {
      m = JSON.parse(fs.readFileSync(process.env.MANIFEST, "utf8"));
    } catch (e) {
      process.stderr.write("manifest.json unreadable or invalid JSON: " + e.message + "\n");
      process.exit(1);
    }
    const out = eval(process.argv[1]);
    const s = out == null ? "" : String(out);
    // Always newline-terminate non-empty output so bash `while read` keeps the
    // last line. Command substitution $(...) strips it for scalar callers.
    process.stdout.write(s === "" ? "" : s + "\n");
  ' "$1" || die "manifest_get failed (see error above; manifest: $MANIFEST)"
}

# ── Community-plugin state (pinned release vs what is installed) ─────────────
# obsidian_plugin_state <vault> <plugin-id>
# Prints one line: "<state>|<installed version>|<pinned version>|<detail>"
# ("|" and not a tab: read collapses runs of whitespace separators, which
# would shift the fields whenever one is empty).
# The pin is what a fresh install gets. After that Obsidian's own updater and
# the user own the plugin's version, so "newer" is healthy, never drift.
#   absent     no plugin directory
#   incomplete directory without main.js or manifest.json
#   custom     not pinned in manifest.json (installed with --allow-unverified)
#   match      every pinned asset hash matches
#   newer      installed version is above the pin (updated in Obsidian)
#   older      installed version is below the pin
#   modified   same version as the pin but files differ, or version unreadable
# <detail> lists the differing assets (modified) and is empty otherwise.
obsidian_plugin_state() {
  have_cmd node || die "node is required to read manifest.json (brew install node)."
  node -e '
    const fs=require("fs"),path=require("path"),crypto=require("crypto");
    const [vault,id]=process.argv.slice(1);
    const out=(s,have,pin,detail)=>{console.log([s,have||"",pin||"",detail||""].join("|"));process.exit(0)};
    let m;
    try{m=JSON.parse(fs.readFileSync(process.env.MANIFEST,"utf8"))}
    catch(e){process.stderr.write("manifest.json unreadable or invalid JSON: "+e.message+"\n");process.exit(1)}
    const p=(m.obsidianPlugins||[]).find(x=>x.id===id);
    const pin=p?String(p.version||p.tag||"").replace(/^v/,""):"";
    const dir=path.join(vault,".obsidian","plugins",id);
    if(!fs.existsSync(dir)) out("absent","",pin);
    const has=f=>fs.existsSync(path.join(dir,f));
    let have="";
    try{have=String(JSON.parse(fs.readFileSync(path.join(dir,"manifest.json"),"utf8")).version||"")}catch(e){}
    if(!has("main.js")||!has("manifest.json")) out("incomplete",have,pin);
    if(!p) out("custom",have,"");
    const want=p.sha256||{},diff=[];
    for(const a of ["manifest.json","main.js","styles.css"]){
      if(want[a]){
        let got="";
        try{got=crypto.createHash("sha256").update(fs.readFileSync(path.join(dir,a))).digest("hex")}catch(e){}
        if(got!==want[a]) diff.push(a);
      } else if(a==="styles.css"&&has(a)) diff.push("stale styles.css");
    }
    if(!diff.length) out("match",have,pin);
    // Numeric components first; with those equal, a prerelease sorts below
    // its release and two prereleases compare part by part.
    const parse=v=>{const r=/^v?(\d+(?:\.\d+)*)(?:-([0-9A-Za-z.-]+))?(?:\+.*)?$/.exec(v);
      return r?{n:r[1].split(".").map(Number),pre:r[2]?r[2].split("."):null}:null};
    const cmp=(a,b)=>{
      for(let i=0;i<Math.max(a.n.length,b.n.length);i++){
        const d=(a.n[i]||0)-(b.n[i]||0); if(d) return d<0?-1:1;
      }
      if(!a.pre&&!b.pre) return 0;
      if(!a.pre) return 1;
      if(!b.pre) return -1;
      for(let i=0;i<Math.max(a.pre.length,b.pre.length);i++){
        const x=a.pre[i],y=b.pre[i];
        if(x===undefined) return -1;
        if(y===undefined) return 1;
        const nx=/^\d+$/.test(x),ny=/^\d+$/.test(y);
        if(nx&&ny){ if(+x!==+y) return +x<+y?-1:1; }
        else if(nx!==ny) return nx?-1:1;
        else if(x!==y) return x<y?-1:1;
      }
      return 0;
    };
    const A=parse(have),B=parse(pin);
    if(!A||!B) out("modified",have,pin,diff.join(", "));
    const c=cmp(A,B);
    out(c>0?"newer":c<0?"older":"modified",have,pin,c===0?diff.join(", "):"");
  ' "$1" "$2"
}
