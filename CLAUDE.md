# CLAUDE.md

Guidance for Claude Code when working in this repository.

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
Obsidian MCP server, git sync + backup, and the ported source skills. See
`ATTRIBUTION.md`.

Install (from the TechTrip-AI-plugins catalog, which also lists the claude-obsidian fork;
this repo has no marketplace.json of its own since 0.2.21):
```
claude plugin marketplace add TechTripAi/TechTrip-AI-plugins
claude plugin install techtrip-secondbrain@TechTrip-AI-plugins
```

## Architecture

- **`manifest.json`** — single source of truth (binaries, apps, community plugins,
  claude-obsidian entry, MCP server, skills). `precheck` audits against it; every
  `setup-*.sh` reads it. Change what gets installed here, not in the scripts.
- **`bin/*.sh`** — the setup workflow, run in order: `precheck` → `setup-deps` →
  `setup-obsidian` → `setup-claude-obsidian` → `setup-vault` → `setup-mcp` →
  `setup-sync` → `setup-features` → `setup-harnesses` → `doctor` (+ `repair-mcp`,
  `prune-permissions`, `update`). `setup-harnesses` symlinks the installed plugin
  skills into the
  cross-vendor dirs (`~/.agents/skills`, `~/.codex/skills`) and stamps vault parity
  artifacts — it must re-run after every plugin update or the links go stale
  (`bin/update.sh` and the `/secondbrain` re-run both do; `doctor` flags stale
  links). `prune-permissions` removes `settings.local.json` permission rules
  stranded by plugin updates (they embed versioned plugin-cache paths; `doctor`
  counts them, `update.sh` offers the prune, backups land in
  `~/.config/techtrip-secondbrain/permission-backups/`). Each is
  **idempotent** and **interactive**.
- **Optional features are asked inline during setup; consent is tiered.** Their skills
  always ship; their runtimes are installed by **`bin/setup-features.sh`** (re-runnable;
  `setup-features.sh <vault> youtube|voice|notebooklm` targets one), which the
  `secondbrain` skill drives per-answer during setup instead of deferring. Driven by
  `manifest.json → optionalFeatures`, which splits them: **YouTube/`yt-dlp`** (also
  the runtime of `x-fetch`) and
  **Voice/`whisperkit-cli`** (on-device audio transcription; first run downloads a
  CoreML model once) carry
  `defaultEnabled: true` (harmless freebies — `offer_install` with Enter = run)
  while **NotebookLM** (data egress to Google + interactive `notebooklm login`)
  carries a `consentNote` printed before a default-no opt-in confirm, with
  `offer_install` handling only the *how* after a yes — never enable it
  unprompted.
  (Syncthing was removed; `setup-sync.sh` is git-only and may offer to delete a
  legacy vault `.stignore` — it never uninstalls Syncthing itself.) Binaries
  carrying `"optional": true` (e.g. `yt-dlp`) are skipped by `setup-deps`, shown as
  `optional` by `precheck`, and reported on/off (never failed) by `doctor`. `uv` stays
  **required** (the MCP server needs `uvx`), so "NotebookLM optional" means the
  `notebooklm-py` install + login, not `uv`. `/brain-dump` §11 is the user-facing
  reference for enabling/disabling features after setup.
- **Destructive/out-of-flow utilities** (not part of the setup order, each own
  backup + typed-phrase consent): **`bin/reset-vault.sh`** empties a vault to
  empty — default *content reset* clears the knowledge (`wiki/`, `.raw/`,
  `.vault-meta/`, attachments, scaffold root) but keeps the wiring (`.obsidian/`
  + REST key, git history, harness artifacts) so MCP keeps working;
  `--scorch` retires the whole vault (`mv` aside, never deletes) and
  re-scaffolds fresh, which *retires the REST key* so MCP must be re-keyed
  (`setup-mcp.sh`). Always makes a verified `tar.gz` (+ git bundle when a repo)
  under `$HOME/vault-backups` before anything destructive.
  **`bin/disarm-dragonscale.sh`** turns OFF claude-obsidian's DragonScale
  addressing (Mechanism 2) — a vault that ever received his
  `scripts/allocate-address.sh` + `.vault-meta/` silently mints monotonic
  `address:` fields guarded only by machine-local flock, which collides under
  this project's two-machine git model. DragonScale is out of scope; the script
  removes only the arming files (confirm-gated, default-NO, backed up) and never
  rewrites existing `address:` frontmatter.
- **`bin/update.sh`** updates an existing install: refresh the catalog → update
  the `techtrip-secondbrain` + `claude-obsidian` plugins → re-run `setup-vault` to
  add missing community plugins and offer upgrades for ones older than the pin
  (never a downgrade) → `doctor`. Never touches notes, git
  history, the MCP key, or feature choices.
- **`scripts/common.sh`** — sourced by everything: logging, `confirm()`,
  `offer_install()`, `run()`, dry-run, `manifest_get`, vault-path state,
  claude-obsidian locate/version helpers.
- **`scripts/install-obsidian-plugin.sh`** — installs a community plugin by
  downloading its GitHub-release assets into `<vault>/.obsidian/plugins/<id>/` (no
  Obsidian plugin CLI exists). Downloads are pinned to the manifest's `tag` and
  verified against its `sha256` map; a mismatch aborts the install. **The pin is
  what a fresh install gets, not a state the vault is held to:** once installed,
  Obsidian's updater and the user own a plugin's version. `obsidian_plugin_state`
  (`common.sh`) classifies an install and both the installer and `doctor` act on
  it: newer than the pin is healthy and left alone (a downgrade needs the
  explicit `--downgrade` flag; `--yes` never implies it), older is offered an
  upgrade, same version with different files is offered a verified reinstall.
  Refresh pins with `scripts/pin-obsidian-plugins.sh` at each release and review
  the manifest diff before committing.
- **`skills/`** — `secondbrain` (setup orchestrator) + `secondbrain-doctor` (integrity
 check + MCP repair) + `mode-fit` (post-install three-question check that the
 `/wiki` mode fits real use; adds folders + filing rules or hands over a rebuild
 prompt; records a Mode rationale block in the vault CLAUDE.md) + `brain-dump` (instructional usage tutorial — hands the user
 prompts to run, executes nothing; vault-agnostic, re-runnable) + `new-idea`
 (greenfield origination-project scaffolder; vault-side templates +
 `origination-workflow.md` ship in `assets/vault/`, seeded by `setup-vault.sh`;
 `doctor` reports stale/unindexed projects, advisory only) + ported `yt-fetch` /
 `voice-fetch` / `notebooklm-ingest` + `x-fetch` (X/Twitter post fetcher: `yt-dlp`
 reads the post's text + metadata; a video post is downloaded to a temp dir and
 transcribed on-device with `whisperkit-cli` when the voice feature is enabled,
 else filed as text + a warning; lands `source_type: post` in `.raw/posts/`; shares
 the `youtube` feature, no third consent) + `code-fetch` (codebase reading pass: its
 script stages a repo — shallow clone + inventory — then the agent reads the
 code itself and writes one semantic digest to `.raw/code/` for ingest; needs
 only `git`, so it is always available, not an optional feature). Each has a
 matching `commands/*.md` where relevant.

## Conventions (follow these when editing)

- **Every `bin/`/`scripts/` file sources `common.sh`** and uses its helpers — never
  reimplement logging or confirm. New scripts: `source .../scripts/common.sh`,
  `parse_common_flags "$@"; set -- ${TSB_ARGS[@]+"${TSB_ARGS[@]}"}`
  (the `:-` form injects a phantom empty positional when no args remain).
- **Respect `--dry-run` and `--yes`.** Any mutation must go through `run "<desc>" --
  <cmd>` (honors dry-run) or be guarded by `[ "$TSB_DRY_RUN" = 1 ]`. Flags are
  **exported** so child scripts inherit them — do not break that.
- **Idempotent:** detect already-present state and skip; a second run must mutate
  nothing and report green.
- **Destructive actions use `confirm_phrase "<phrase>" "<prompt>"`, not
  `confirm()`** — the user must *type* the exact phrase, so a stray Enter or
  buffered keystroke can never authorize a vault reset/uninstall. `--yes` and
  `--dry-run` bypass it; no TTY declines (never consents on the user's behalf).
  No-TTY runs (Claude Code, hooks, CI) relay consent with `--ack "<phrase>"` /
  `TSB_ACK_PHRASE`: the user types the phrase in chat and the agent passes it
  through verbatim — it must match exactly, is one-shot, and is never exported
  to child scripts. Reserve `confirm_phrase` for actions that delete or
  displace user data; ordinary installs stay on `confirm()`/`confirm_yes()`.
- **External software installs go through `offer_install()`** (instruct-then-offer:
  print the exact native command, then run-for-me / self-install with pause +
  re-probe / skip) — never a bare `confirm` + brew. Project-owned artifacts
  (pinned plugin downloads, MCP key, scaffolds, symlinks) keep
  `confirm()`/`confirm_yes()`. The `secondbrain` skill relays chat consent via
  per-step `--yes` (scripts it runs have no TTY — see the skill's "You are the
  TTY" section).
- **`TSB_` is the env-var prefix** (was `CSB_`; don't reintroduce `CSB_`).
- **JSON is read/written with `node`** (a hard dependency), not `jq`/`sed`.
- **`manifest_get`** newline-terminates list output so bash `while read` keeps the
  last line — keep that when editing it.
- **Never write into `~/.claude/plugins/cache/**` (his plugin).** We install it via
  the official CLI, read/execute it, but never patch it.
- **`bin/*.sh` is the git-clone door only.** Any user-facing text (README, skills,
  commands, script output) that offers a `bash bin/…` command must say it's for
  git-clone users and route marketplace installs to the skills (`/secondbrain`,
  `/secondbrain-doctor`, `/brain-dump`) — a marketplace install has no repo to run
  `bin/` from. Claude-facing skill steps are exempt (skills execute from the
  plugin root either way).
- **Never uninstall or stop external software.** Scripts may only remove
  artifacts this project itself created (e.g. a vault `.stignore`). Anything
  brew/uv/npm-installed — even if we installed it — may serve other purposes on
  the user's machine; print the manual removal commands and let the user decide.
- **MCP is machine-global** (user scope in `~/.claude.json`, one server / one port
  27124 / one key). Design assumes **one vault per machine**.
- **Two-machine model:** plain git — the second machine is a `git clone` of the
  vault remote, with pull-before / push-after under the single-writer rule. Each
  machine mints its own REST API key. Machine-local state
  (`.vault-meta/locks/`, `transport.json`) stays out of git via the vault
  `.gitignore`.
- **`hooks/hooks.json` ships exactly one hook** — the SessionStart doctor
  reminder (`hooks/doctor-reminder.sh`; self-confining, offer-only, always
  exits 0). Never delete the `hooks` key (plugin load error) and never add
  vault **runtime** hooks — claude-obsidian owns those, and plugin hooks are
  machine-global, so duplicates double-fire; any future hook must confine
  itself the same way. AGENTS.md and `hooks/README.md` carry the authoritative
  wording — keep this bullet in lockstep with them.
- **Fetchers are anonymous by default; browser-cookie reuse is user-only.**
  `yt-fetch`/`x-fetch` run `yt-dlp` with no cookies. `YT_FETCH_COOKIES_BROWSER` /
  `X_FETCH_COOKIES_BROWSER` are per-run opt-ins the *user* sets; skills forbid the
  agent from setting them, never suggest them for 429s, and the scripts accept
  only a browser name + optional profile *name* (no paths — yt-dlp's syntax would
  take one). Recommend Firefox + a spare account (Chrome → Keychain dialog,
  Safari → Full Disk Access). Any new fetcher with a cookie hatch follows this.
- **Auth probes must hit `/vault/`** (authenticated), not `/` (public, 200s with any
  key) — otherwise the key handshake isn't actually validated.
- **Attribution:** wherever code references claude-obsidian's repo, credit AgriciDaniel
  with the URL. Never ship his `WIKI.md`/`CLAUDE.md`/config — those arrive via his
  plugin.

## Testing

`tests/*.sh` are hermetic: each builds what it needs under a temporary directory with a
fake `HOME`, and touches no real vault or user state. CI runs them, with a shell syntax
check, for every pull request and on `main` (`.github/workflows/test.yml`) in two jobs:
`test` on Linux, which `main` requires green on a pull request, and `test-macos` on a Mac,
which is not required (macOS runners can be unavailable for long stretches) but should be
green on `main` before a release is listed in the catalog. Tests that drive a script
guarded by `require_macos` source `tests/lib/fake-macos.sh`, which stands in for `uname`
and `brew` off macOS; the shipped scripts keep their guard. A test must pass on both
platforms: no BSD-only or GNU-only command forms without a fallback.
```
for t in tests/*.sh; do bash "$t" || echo "FAIL $t"; done   # the test suite
```

For changes the tests do not reach, validate by hand with:
```
for f in bin/*.sh scripts/*.sh; do bash -n "$f"; done      # syntax
bash bin/precheck.sh                                        # report-only audit
bash bin/setup-vault.sh ~/llm-wiki-test --dry-run --yes     # dry-run (no mutations)
bash bin/setup-vault.sh ~/llm-wiki-test --yes && bash bin/doctor.sh ~/llm-wiki-test
bash bin/setup-features.sh ~/llm-wiki-test --dry-run --yes  # optional-features enabler
bash bin/update.sh ~/llm-wiki-test --dry-run --yes          # in-place updater
rm -rf ~/llm-wiki-test                                      # clean up throwaway vault
```
A real run only downloads into a throwaway vault and does not touch global
`~/.claude.json` when the `obsidian` MCP server is already registered.

## Scope

macOS-only MVP; generic empty scaffold (no personal content). Deferred: Windows/Linux,
cloning personal content, `pocket-sync`, auto-installing Claude Code/Homebrew,
multi-vault-per-machine.

## Meta

- License: **FSL-1.1-MIT** (`LICENSE.md`) — source-available, converts to MIT 2 years
  after each release. Copyright 2026 Terry Trippany (Try AI Solutions).
- Owner/repo: `TechTripAi/techtrip-secondbrain`.
- Packaging, naming and release rules for every TechTrip plugin:
  https://github.com/TechTripAi/TechTrip-AI-plugins/blob/main/docs/packaging.md
  (the catalog's `docs/packaging.md`). Follow it; do not restate it here.
