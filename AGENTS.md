# AGENTS.md

Guidance for AI coding agents (Cursor, Codex, etc.) working in this repository.

## What this is

**`techtrip-secondbrain`** is a Claude Code plugin that bootstraps a generic,
out-of-the-box LLM Wiki "second brain" on a fresh **macOS** machine. It is an
**orchestrator / enhancement layer**: the actual wiki runtime is
[`claude-obsidian`](https://github.com/AgriciDaniel/claude-obsidian) by AgriciDaniel
(MIT), which this project **installs at setup time from a lightly-patched fork it
maintains** ([`TechTripAi/claude-obsidian`](https://github.com/TechTripAi/claude-obsidian))
— bug fixes plus maintenance additions proposed upstream as candidate PRs (upstream is
backlogged; e.g. issue #116, the 1.9.3 maintenance suite), tracking upstream via git
remote for periodic sync. Nothing of his
is vendored or copied into this repo. `techtrip-secondbrain` only fills the gaps that
plugin leaves manual: installing Obsidian + community plugins, wiring/repairing the
Obsidian MCP server, git sync + backup, and the ported source skills.

## Architecture

- **`manifest.json`** — single source of truth (binaries, apps, community plugins,
  claude-obsidian entry, MCP server, skills). `precheck` audits against it; every
  `setup-*.sh` reads it. Change what gets installed here, not in the scripts.
- **`bin/*.sh`** — idempotent setup steps run in order:
  `precheck → setup-deps → setup-obsidian → setup-claude-obsidian → setup-vault → setup-mcp → setup-sync → setup-features → setup-harnesses → doctor` (+ `repair-mcp`, `prune-permissions`, `update`). `prune-permissions.sh` removes `settings.local.json` permission rules stranded by plugin updates (they embed versioned plugin-cache paths; `doctor` counts them report-only, `update.sh` offers the prune, and only provably dead rules are removed after a backup). Optional features are consent-tiered: YouTube/`yt-dlp` and Voice/`whisperkit-cli` (on-device transcription) are default-yes freebies; NotebookLM (data egress to Google) is explicit opt-in — the setup skill asks inline (instruct-then-offer: show the exact install command, ask run-for-me vs self-install, re-check after) and drives `setup-features.sh` per answer. Syncthing was removed; `setup-sync.sh` is git-only and may offer to delete a legacy vault `.stignore` — it never stops or uninstalls Syncthing itself (external software the user may need).
- **`scripts/common.sh`** — sourced by every script: logging, `confirm()`,
  `offer_install()`, `run()`, dry-run, `manifest_get`, vault-path state,
  claude-obsidian locate/version helpers.
- **`scripts/install-obsidian-plugin.sh`** — installs a community plugin by downloading
  GitHub-release assets into `<vault>/.obsidian/plugins/<id>/`. The manifest pin is
  what a fresh install gets, not a state the vault is held to: a plugin the user
  updated in Obsidian is newer than the pin and is never reverted (a downgrade
  needs the explicit `--downgrade` flag; `--yes` never implies it). Older than the
  pin is offered an upgrade; same version with different files is offered a
  verified reinstall. `obsidian_plugin_state` in `common.sh` is the one classifier
  the installer and `doctor` share.
- **`skills/`** — `secondbrain` (setup orchestrator) + `secondbrain-doctor` (integrity
  check + MCP repair) + `mode-fit` (post-install three-question check that the
  `/wiki` mode fits real use; adds folders + filing rules or hands over a rebuild
  prompt; records a Mode rationale block in the vault CLAUDE.md) + `brain-dump` (instructional usage tutorial — hands the user
  prompts to run, executes nothing; vault-agnostic, re-runnable) + `new-idea`
  (greenfield origination-project scaffolder; its vault-side templates +
  `origination-workflow.md` live in `assets/vault/` and are seeded by
  `setup-vault.sh`; `doctor` reports stale/unindexed projects, advisory only) +
  ported `yt-fetch` / `voice-fetch` / `notebooklm-ingest`, `x-fetch` (X/Twitter
  posts: text + metadata via `yt-dlp`, video posts transcribed on-device via
  `whisperkit-cli` when present; `.raw/posts/`; shares the `youtube` feature), and `code-fetch`
 (codebase reading pass: its script stages a repo — shallow clone + inventory —
 then the agent reads the code and writes one semantic digest to `.raw/code/`
 for ingest; needs only `git`, so it is always available, not an optional
 feature).

## Conventions

- **Source `common.sh`** in every `bin/`/`scripts/` file. New scripts must begin with
  `source .../scripts/common.sh` then `parse_common_flags "$@"; set -- ${TSB_ARGS[@]+"${TSB_ARGS[@]}"}`
  (the `:-` form injects a phantom empty positional when no args remain).
- **Respect `--dry-run` and `--yes`**: any mutation must go through `run "<desc>" -- <cmd>`
  (honors dry-run) or be guarded by `[ "$TSB_DRY_RUN" = 1 ]`. Flags are exported so
  child scripts inherit them — do not break that.
- **Idempotent**: detect already-present state and skip. A second run must mutate
  nothing and report green.
- **Never uninstall or stop external software.** Scripts may only remove
  artifacts this project itself created (e.g. a vault `.stignore`). Anything
  brew/uv/npm-installed — even if we installed it — may serve other purposes on
  the user's machine; print the manual removal commands and let the user decide.
- **External software installs go through `offer_install()`** (instruct-then-offer:
  print the exact native command, then run-for-me / self-install with pause +
  re-probe / skip) — never a bare `confirm` + brew. Project-owned artifacts
  (pinned plugin downloads, MCP key, scaffolds, symlinks) keep
  `confirm()`/`confirm_yes()`.
- **`TSB_` is the env-var prefix** — never reintroduce the old `CSB_` prefix.
- **JSON is read/written with `node`** (a hard dependency), not `jq` or `sed`.
- **`manifest_get`** newline-terminates list output so `while read` keeps the last
  line — preserve that behavior when editing it.
- **Never write into `~/.claude/plugins/cache/**`** — install claude-obsidian via the
  official CLI, read/execute it, but never patch the installed copy. Fixes for
  claude-obsidian defects go into the **maintained fork**
  ([`TechTripAi/claude-obsidian`](https://github.com/TechTripAi/claude-obsidian) —
  transparent, attributed, MIT, tracks upstream) **and are filed upstream** (e.g.
  issue #116), never as runtime patches to a user's cache. A cache patch hides the bug
  from the maintainer and creates same-version/different-behavior skew across machines;
  the fork does the opposite — one consistent, versioned source everyone installs.
  Detecting and *reporting* a defect (e.g. in `doctor.sh`) is fine; mutating the
  installed files is not.
- **Every release that changes shipped files must bump the plugin `version`**
  (in `.claude-plugin/plugin.json` here AND the `techtrip-secondbrain` entry in the
  TechTrip-AI-plugins catalog's `marketplace.json` — NOT the repo's `manifest.json`,
  which has no version field). The same release sets the version line at the top
  of `README.md` (`**Version x.y.z** · updated YYYY-MM-DD`);
  `tests/test-readme-version.sh` fails when it disagrees with `plugin.json`.
  `claude plugin update` compares plugin-manifest versions, not file contents: an unbumped
  release makes `marketplace update` pull the new scripts into the marketplace clone
  while `plugin update` reports "already current" and leaves the registry pin
  (`installed_plugins.json`) — and therefore every installed machine — on the old
  cached snapshot.
- **MCP is machine-global**: user scope in `~/.claude.json`, one server, port 27124,
  one key. Design assumes one vault per machine.
- **Two-machine model:** plain git — the second machine is a `git clone` of the
  vault remote, with pull-before / push-after under the single-writer rule. Each
  machine mints its own REST API key. Machine-local state
  (`.vault-meta/locks/`, `transport.json`, caches, the hook log) stays out of git
  via the vault `.gitignore`: `setup-vault.sh` adds the lines listed in
  `manifest.json` `vaultGitignore`, and `doctor` reports a vault that lacks them.
- **`hooks/hooks.json` ships exactly one hook** — the SessionStart doctor
  reminder (`hooks/doctor-reminder.sh`: reads the `last-doctor-run` stamp that
  `bin/doctor.sh` writes, speaks only in sessions starting inside the set-up
  vault, snoozes itself, always exits 0, and only ever asks the agent to
  *offer* a run). Never delete the `hooks` key (plugin load error) and never
  add vault **runtime** hooks — claude-obsidian owns those, and plugin hooks
  are machine-global, so duplicates double-fire; any future hook must confine
  itself the way this one does. See `hooks/README.md` for the design
  consideration.
- **Fetchers are anonymous by default; browser-cookie reuse is user-only.**
  `yt-fetch`/`x-fetch` run `yt-dlp` with no cookies. `YT_FETCH_COOKIES_BROWSER` /
  `X_FETCH_COOKIES_BROWSER` are per-run opt-ins the *user* sets; skills forbid the
  agent from setting them, never suggest them for 429s, and the scripts accept
  only a browser name + optional profile *name* (no paths — yt-dlp's syntax would
  take one). Recommend Firefox + a spare account (Chrome → Keychain dialog,
  Safari → Full Disk Access). Any new fetcher with a cookie hatch follows this.
- **Auth probes must hit `/vault/`** (authenticated), not `/` (public, 200s with any
  key) — otherwise the key handshake is not validated.
- **Attribution**: wherever code references claude-obsidian's repo, credit AgriciDaniel
  with the URL. Never ship his `WIKI.md`/`CLAUDE.md`/config — those arrive via his plugin.

## Validate Changes

```bash
for f in bin/*.sh scripts/*.sh; do bash -n "$f"; done  # syntax check
bash bin/precheck.sh                                    # report-only audit
bash bin/setup-vault.sh ~/llm-wiki-test --dry-run --yes # dry-run, no mutations
bash bin/setup-vault.sh ~/llm-wiki-test --yes && bash bin/doctor.sh ~/llm-wiki-test
rm -rf ~/llm-wiki-test                                  # clean up
```

A real run only downloads into a throwaway vault and does not touch global
`~/.claude.json` when the `obsidian` MCP server is already registered.

## Scope & Constraints

- macOS-only MVP; generic empty scaffold (no personal content).
- Deferred: Windows/Linux, cloning personal content, `pocket-sync`,
  auto-installing Claude Code/Homebrew, multi-vault-per-machine.
- License: **FSL-1.1-MIT** — source-available, converts to MIT 2 years after each
  release. Copyright 2026 Terry Trippany (Try AI Solutions).
- Owner/repo: `TechTripAi/techtrip-secondbrain`.
- Packaging, naming and release rules for every TechTrip plugin:
  https://github.com/TechTripAi/TechTrip-AI-plugins/blob/main/docs/packaging.md
  (the catalog's `docs/packaging.md`). Follow it; do not restate it here.
