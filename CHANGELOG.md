# Changelog

All notable changes to `techtrip-secondbrain` are documented here.
Format loosely follows [Keep a Changelog](https://keepachangelog.com/).

## [Unreleased]

## [0.2.26] — 2026-12-31

### Fixed
- **Community plugins now install on a brand-new vault.** `scripts/install-obsidian-plugin.sh`
  staged each verified release under `.obsidian/` and then moved it to
  `.obsidian/plugins/<id>`, but never created `.obsidian/plugins/`. On a vault that had
  never held a community plugin the move failed with "No such file or directory" for
  every plugin, so the first `/secondbrain` run left the vault with none (and with no
  Local REST API for the MCP step). A second run did not help; the folder had to be
  made by hand. The installer now creates it before the move.
- **`bin/setup-vault.sh` no longer says "Vault ready" when plugins failed to install.**
  It still carries on past a failed plugin, so an offline `update.sh` reaches the MCP
  step, but it now ends with "Vault scaffold incomplete" and names each plugin that
  was not installed. The exit status is unchanged.

- **`doctor` can check the claude-obsidian fork for updates.** The "claude-obsidian
  (fork)" row asked the catalog repository (`TechTripAi/TechTrip-AI-plugins`) for the
  fork's version. The catalog has no `.claude-plugin/plugin.json`, so the lookup always
  failed and the row always read "update check skipped — offline?", online or not. It
  now asks the fork's own repository, taken from the manifest's `homepage`.

- **A scaffolded vault no longer commits machine-local state.** The vault's `.gitignore`
  got one line (the Local REST API plugin folder), so claude-obsidian's runtime files
  under `.vault-meta/` (locks, `transport.json`, caches, the hook log, the per-host
  mode) went into the vault's git history and would conflict on every pull of a
  two-machine vault. `bin/setup-vault.sh` now adds the lines in `manifest.json`'s new
  `vaultGitignore` list, only those that are missing, and never rewrites what is there;
  an existing vault gets them on the next `/secondbrain` or `update.sh` run. `doctor`
  has a "machine-local state (.gitignore)" row that reports missing lines, and files
  committed before the lines existed, with the command to untrack them. The scaffold
  never untracks a file itself.

### Changed
- **Tested claude-obsidian version is 1.9.9** (transport detection for installed
  plugins).

### Added
- **`tests/test-fork-update-check.sh`**.
- **`tests/test-vault-gitignore.sh`**.
- **`tests/test-fresh-vault-plugin-install.sh`**: installs into a vault with no
  `.obsidian/plugins/`, into a vault folder that does not exist, and through the whole
  scaffold, and checks the scaffold's report when a download fails.

## [0.2.25] — 2026-12-17

### Fixed
- **Community plugins updated in Obsidian are no longer treated as drift or
  reverted.** The installer compared file hashes with the manifest pin and nothing
  else, so a plugin the user had updated in Obsidian showed as `check … drift` in
  `doctor`, and `setup-vault.sh` (also run by `update.sh` and a `/secondbrain`
  re-run) silently replaced it with the older pinned release, across a major
  version in the case of `obsidian-local-rest-api` 5.x → 4.1.3. The pin is now what
  a fresh install gets, not a state the vault is held to. A shared classifier
  (`obsidian_plugin_state` in `scripts/common.sh`) compares versions first:
  newer than the pin is `ok` in `doctor` and left alone by the installer; older is
  offered an upgrade; same version with different files is offered a verified
  reinstall; absent is installed as before.

### Added
- **`--downgrade` on `scripts/install-obsidian-plugin.sh`**, the only way to return
  a newer plugin to its pin. It is per plugin, shows the from and to versions, and
  `--yes` never implies it.
- **`/secondbrain-doctor` section "Community-plugin versions"**: how to read the new
  rows, and the rule that the agent never downgrades a plugin to clear a row.

### Fixed
- **`doctor` reads the REST API config's file mode correctly on Linux.** It tried the
  BSD `stat -f` form first, which GNU `stat` accepts with a different meaning, so the
  fallback never ran. `voice-fetch` had the same ordering for a file's date. No change
  on macOS.

### Changed
- **The required CI check runs on Linux; macOS is a second, non-required job.** The
  tests never needed a Mac, but the single macOS job meant a GitHub runner shortage
  blocked every merge. Tests that drive a macOS-guarded script use stand-ins for
  `uname` and `brew` (`tests/lib/fake-macos.sh`); the shipped scripts keep their guard.
- **README opens with the version, install and update.** A version line with the
  release date sits under the banner, followed by the install commands and the two
  update commands; `tests/test-readme-version.sh` keeps the line in step with
  `plugin.json`.
- `update.sh` step 3 is "Check community plugins" (was "Re-pin community plugins");
  the updating and plugin reference docs describe the new behavior.

## [0.2.24] — 2026-11-03

### Changed
- Track claude-obsidian **1.9.8** as the tested version (`manifest.json`
  `claudePlugins[0].testedVersion`). 0.2.23 shipped with the pin still at 1.9.7, so
  `doctor` showed an advisory version-drift row on every up-to-date machine.

## [0.2.23] — 2026-11-03

### Added
- **`mode-fit` skill + `/mode-fit` command, and step 11 of `/secondbrain`.** A one-time
  post-install conversation that checks whether the wiki mode `/wiki` chose fits how
  the user will actually use the vault: three questions with examples (what goes into
  `.raw/`, what should come out, who reads it and how fast it changes), a verdict
  (fits / insufficient / wrong), then either a recorded "fits", added folders + filing
  rules (additive, safe), or a filled-in `/wiki` rebuild prompt (empty vault only).
  Always writes a `## Mode rationale` block to the vault `CLAUDE.md` and a log entry.
  Re-runnable; once sources exist it says a restructure is a migration and prefers
  adding over rebuilding. On a `/secondbrain` re-run against a populated vault with no
  Mode rationale block it offers `/mode-fit` in one line and stops, so updating stays a
  no-op for existing vaults; a guided migration for earlier users is a future release. Motivation: a user picked Mode D from one-line labels for a
  research-and-writing vault and discovered the mismatch only after scaffolding.
- **`/brain-dump` Section 14 — Modes & mode fit.** The six modes side by side (feed in,
  atomic unit, get out), the core folders every mode keeps, combining, why custom is
  normal, and the `/mode-fit` prompt. "Where to go next" moves to Section 15.

### Fixed
- **WhisperKit error text no longer lands in the wiki as a transcript.** `whisperkit-cli`
  reports some failures (unreadable media, CoreAudio errors) on stdout with exit 0;
  `x-fetch` and `voice-fetch` now treat an `Error when transcribing` line as a failure
  (x-fetch drops the clip and emits its no-transcript warning; voice-fetch exits 4).
- **Fetch scripts honor `HOMEBREW_PREFIX`.** Every script that appends the Homebrew bin
  dir to `PATH` now uses `${HOMEBREW_PREFIX:-/opt/homebrew}/bin`, so Intel Macs
  (`/usr/local`) resolve brew binaries too. `tests/test-input-hardening.sh` points it at
  an empty dir, which fixes the suite failing on any machine with a real `whisperkit-cli`
  installed (the "no transcriber" case was finding the real binary through
  `/opt/homebrew/bin`).

### Changed
- `/secondbrain` after-setup guidance now sends users to `/wiki` and then `/mode-fit`,
  notes that claude-obsidian 1.9.8+ shows the six modes side by side before asking, and
  says once that a mode is a folder set plus filing rules, not an Obsidian feature.
- `commands/brain-dump.md`: the maintenance / features / sync bullets now cite Sections
  11 / 12 / 13, matching the skill (they were off by one).

## [0.2.22] — 2026-11-03

### Added
- **Scaffolds lint-clean under claude-obsidian 1.9.7's deterministic engine.**
  `setup-vault` seeds `.vault-meta/lint-allowlist.json` excluding `wiki/meta/templates/*`
  (existence-guarded, never overwritten): the Obsidian Templates folder shares basenames
  with every stamped project, so left in scope it made each in-project wikilink ambiguous.
  The bundled origination workflow page gains `status` and `updated` and refers to the
  template folder as a path instead of a wikilink; the project templates' `<[[...]]>`
  placeholders are code spans (the engine ignores code). Result: a fresh scaffold and a
  freshly stamped, index-registered project report zero findings.
  `tests/test-lint-clean-scaffold.sh` proves it hermetically against a claude-obsidian
  1.9.7 checkout or plugin cache (skips otherwise). Existing vaults: re-run
  `bash bin/setup-vault.sh <vault>` to seed the lint config (it never overwrites), and
  apply the two page edits above by hand or follow `lint the wiki`.
- **Version floors for prerequisites.** `manifest.json` binaries may declare
  `minVersion` (X.Y). `precheck` and `doctor` report a binary that is present but below
  its floor as outdated (precheck counts it as missing), and `setup-deps` offers the
  install command to upgrade it instead of saying "already installed". The install
  probe then demands the floor, so an older binary still first on PATH cannot pass.
  First user: `python3` declares `3.11`, which claude-obsidian 1.9.7's lint engine
  needs. macOS ships `/usr/bin/python3` 3.9.6, so a Mac without Homebrew Python used to
  pass precheck and fail at the first lint. `tests/test-version-floor.sh` covers the
  comparator, the probe, precheck, and setup-deps with shimmed interpreters.

### Changed
- **README reordered for first-time readers.** "What is a second brain?" now opens the
  page, followed by Requirements and Install; the two release notes moved below "How
  TechTrip-SecondBrain Makes Life Easy." No content was changed, only order.
- **Tested fork version is claude-obsidian 1.9.7**, which ships a deterministic lint
  engine (`scripts/wiki-lint.py`, Python 3.11+) so Claude Code, Codex, and Copilot all
  produce the same `wiki-lint` report. `manifest.json` notes the Python floor on the
  `python3` prerequisite; precheck and doctor surface the usual non-failing drift note
  on machines still running 1.9.6.

## [0.2.21] — 2026-09-25

### Changed
- **Distributed through the TechTrip-AI-plugins catalog; standalone marketplace retired.**
  `techtrip-secondbrain` is now an entry in
  [TechTripAi/TechTrip-AI-plugins](https://github.com/TechTripAi/TechTrip-AI-plugins),
  the single marketplace for everything TechTrip AI releases. This repository's own
  `.claude-plugin/marketplace.json` is removed. Install with
  `claude plugin marketplace add TechTripAi/TechTrip-AI-plugins` and
  `claude plugin install techtrip-secondbrain@TechTrip-AI-plugins`. Existing installs
  from the old `techtrip-secondbrain` marketplace remove it and reinstall from the
  catalog (README "Install").
- **claude-obsidian is installed from the catalog too.** `manifest.json` now points
  `claudePlugins[0].marketplace` at `TechTripAi/TechTrip-AI-plugins` with slug
  `claude-obsidian@TechTrip-AI-plugins`; `setup-claude-obsidian.sh` needs no code change
  since it reads both from the manifest, and its existing "installed from a different
  marketplace" branch migrates a `techtripai-claude-obsidian` install to the catalog slug.
  Fork posture note updated: upstream does not take the fork's changes, so the fork is
  maintained independently.
- README, CLAUDE.md, AGENTS.md and `bin/update.sh` comments updated to match.

## [0.2.20] — 2026-09-15

### Added
- **`x-fetch` — X (Twitter) posts become a source type.** Exactly the yt-fetch
  shape: skill + `commands/x-fetch.md` + `scripts/x-fetch.sh` + `x_emit.py`,
  writing only to `.raw/posts/` and handing off to `ingest`. `yt-dlp`'s X
  extractor supplies the post's text + metadata (author, handle, date,
  likes/reposts, canonical URL) — text-only posts work because the script
  passes `--ignore-no-formats-error`, which turns the extractor's "no video in
  this tweet" error into an ordinary metadata file. **Video posts get the
  YouTube treatment:** the smallest progressive mp4 with audio is downloaded to
  a temp dir (no ffmpeg needed), transcribed **on-device** with `whisperkit-cli`
  — the Voice feature's engine — and filed under `## Video transcript`
  headings (one per clip for multi-video posts); the media is removed on exit,
  so nothing but markdown enters the vault. Without `whisperkit-cli` the fetch
  still succeeds with the post text and a warning callout where the transcript
  would go. **No new optional feature:** x-fetch shares the `youtube` feature
  (`yt-dlp`) and optionally the `voice` feature — `manifest.json`,
  `setup-features.sh`, `/secondbrain`, and `/brain-dump` §3b/§12 wording now say
  so. Hardened the same way as yt-fetch/voice-fetch: the URL must be http(s)
  **and** an X status URL (profiles, Spaces, dash-prefixed args are rejected
  before `yt-dlp` runs), all metadata is JSON-escaped into the frontmatter, and
  the post text is blockquoted so a hostile post can't inject headings or
  frontmatter fences. `X_FETCH_TRANSCRIBE=0` and `VOICE_FETCH_MODEL` are honored
  from the environment. Fetches are **anonymous by default** (no browser, no
  cookies); `X_FETCH_COOKIES_BROWSER` is a user-only opt-in that the skill forbids
  the agent from setting itself, accepts only a browser name plus an optional
  profile *name* (no paths), and documents the macOS traps (Chrome's Keychain
  dialog, Safari's Full Disk Access, X account lockouts) with Firefox + a spare
  account as the recommendation. Covered offline by
  `tests/test-input-hardening.sh` (fake `yt-dlp` + fake `whisperkit-cli`).
- **`yt-fetch` gets the same cookie guard.** `YT_FETCH_COOKIES_BROWSER` was passed
  to `yt-dlp` verbatim; it is now validated the same way (browser name +
  optional profile *name*, no paths), announced on stderr when in use, and
  documented as user-only opt-in for age-gated / members-only videos. The old
  failure hint that suggested cookies as a fix for HTTP 429 is gone — logged-in
  limits are per account and yt-dlp warns that cookies with YouTube risk the
  account; the advice is now wait and retry.

## [0.2.19] — 2026-08-13

### Fixed
- **MCP server crash on fresh installs: pin the `mcp` SDK below 2.0.** The
  registered command in `manifest.json` is now
  `uvx --from mcp-obsidian==0.2.2 --with 'mcp<2' mcp-obsidian`. mcp-obsidian
  0.2.2 leaves its `mcp` SDK dependency unpinned, and mcp 2.0.0 removed the
  `Server.list_tools()` decorator it uses — so a fresh registration crashed on
  import (`AttributeError: 'Server' object has no attribute 'list_tools'`),
  which Claude surfaces as `CONNECTION_CLOSED` even with Obsidian and the Local
  REST API healthy. Worse, on machines where the pin had been added by hand,
  `doctor.sh`/`repair-mcp.sh` flagged the working registration as drift and
  setup-mcp's reconcile reverted it to the broken command. Because doctor,
  repair, and setup all validate against `manifest.json`, the one-line manifest
  change fixes registration, drift detection, and reconciliation together.
  Documented in `skills/secondbrain/references/mcp.md`; the reconciliation test
  now asserts the pinned args.

## [0.2.18] — 2026-08-13

### Added
- **Periodic doctor reminder — the plugin's first shipped hook.** `bin/doctor.sh`
  now stamps each completed run
  (`~/.config/techtrip-secondbrain/last-doctor-run` — its own state, never the
  vault or machine config), and a new SessionStart hook
  (`hooks/doctor-reminder.sh`) reads the stamp: when the last run is 14+ days
  old (`TSB_DOCTOR_REMIND_DAYS`), it asks the agent to **offer** a
  `/secondbrain-doctor` run — never to run one unprompted. Plugin hooks are
  machine-global, so the hook confines itself hard: silent unless a vault was
  set up and the session starts inside it, one reminder per 3 days
  (`TSB_DOCTOR_REMIND_SNOOZE_DAYS` — declining doesn't nag), always exits 0,
  and `touch ~/.config/techtrip-secondbrain/doctor-reminder.disabled` silences
  it for good. The "hooks stay empty" rule in AGENTS.md / `hooks/README.md` is
  amended, not dropped: vault *runtime* hooks still belong to claude-obsidian
  exclusively. Covered by `tests/test-doctor-reminder.sh`.
- **`new-idea.sh --outcome`** seeds `project.md`'s `outcome:` at scaffold time
  (context-encoded like `--title`/`--claim`), and the skill now has the agent
  ask what 'done' looks like instead of leaving the template placeholder behind.

### Changed
- **Doctor flags a leftover `outcome:` placeholder.** A `project.md` whose
  `outcome:` still carries the scaffold's `<...>` placeholder is reported under
  *metadata incomplete* — the project never declared what 'done' looks like.
  Advisory only, like every origination row: the wording is the user's, so the
  fix is a conversation, not an auto-repair.

## [0.2.17] — 2026-08-10

### Changed
- **External software is now instruct-then-offer, never bare confirm-and-install.**
  New `offer_install()` in `scripts/common.sh`: the exact native command
  (`brew install …`, `uv tool install …`) is always printed first, then the
  user chooses run-it-for-me / I'll-install-it-myself (pause, then re-probe) /
  skip. Self-installs count — a DMG-installed Obsidian passes the app-bundle
  probe just like the cask. Skips never block: precheck flags the gap and
  `/secondbrain` re-offers on any re-run. Converted call sites: `setup-deps.sh`
  (required brew binaries), `setup-obsidian.sh` (the cask), `setup-features.sh`
  (yt-dlp, whisperkit-cli, notebooklm-py), `repair-mcp.sh` (uv). Consent tiers
  are unchanged — freebies keep Enter-installs, NotebookLM keeps its
  consent-note + default-no opt-in before any install offer, and `--yes` still
  auto-runs installs but never `notebooklm login`. Project-owned artifacts
  (pinned community-plugin downloads, the MCP key, scaffolds, harness links)
  keep their existing confirm gates.
- **The `secondbrain` skill now documents that the agent is the TTY.** Scripts
  run through Claude's Bash tool have no TTY, so their prompts decline safely;
  the skill's new "You are the TTY" section has the agent perform the
  instruct-then-offer in chat and relay each single-step consent via a scoped
  `--yes` — with an explicit rule that NotebookLM's `--yes` requires a chat yes
  for NotebookLM specifically, never a bundled one.
- **Maintained fork bumped to `claude-obsidian` 1.9.6** (install-consent
  hardening, all candidate upstream PRs): its `setup-vault.sh` no longer
  overwrites user-tuned `.obsidian/graph.json` / `app.json` /
  `appearance.json` on re-runs — which also means this project's `update.sh`
  re-scaffold stops clobbering those files — and its unpinned ~8MB Excalidraw
  download is consent-gated (secondbrain's own pinned, sha256-verified
  Excalidraw install is unaffected). Its `setup-retrieve.sh` / `setup-mode.sh`
  gain `--vault` so plugin-cache runs can't silently provision the cache, and
  its multi-agent home-directory symlinks now ask first.

## [0.2.16] — 2026-07-29

### Security
- **Community-plugin pins now remain enforced after installation.** Setup and
  update hash the live release assets; drift triggers a verified, same-filesystem
  transactional replacement that preserves `data.json` and unknown plugin files.
  Doctor reports hash drift. Custom unverified installs now require an explicit
  `--allow-unverified` acknowledgement.
- **The Obsidian MCP runtime is pinned to `mcp-obsidian==0.2.2`.** Existing
  registrations reconcile without rotating the vault key, preserve unrelated
  MCP servers, and restore a mode-600 transactional config backup if add fails.
  Doctor checks the command pin, REST-config permissions, Git ignore, and
  accidental tracking without printing secrets.
- **Machine-global hooks are source-confined in maintained fork 1.9.5.** Hook
  commands execute a bundled `${CLAUDE_PLUGIN_ROOT}` dispatcher, never a
  cwd-controlled script, and require a canonical vault marker or strict legacy
  scaffold. Generic `wiki/` repositories are inert; existing vault automation
  and the auto-commit kill switch remain compatible.
- **Source adapters now treat metadata and cleanup paths as hostile input.** A
  shared context encoder prevents YAML/Markdown structure injection; NotebookLM
  rejects option-like/non-URL sources; code-fetch cleanup is confined to a
  canonical generated temp directory; and the Copilot reminder uses an atomic
  owner-only sentinel.

### Fixed
- **Origination freshness metadata is now part of the workflow contract.** The
  Reconcile step covers the whole project state, and the end-of-session ritual
  verifies that every changed project or promoted substrate content page has
  an honest `updated: YYYY-MM-DD`. The `new-idea` skill, portable vault
  `AGENTS.md`, and `/brain-dump` tutorial teach the same rule. Operational
  `index.md`, `log.md`, and `hot.md` remain exempt.
- **All five origination project files now carry `updated:`.** The bundled
  `project.md` template gains the field, and `new-idea.sh` repairs it while
  stamping from an older vault-local template. `decisions.md` remains
  append-only for decision records; bumping its frontmatter date is explicitly
  required metadata maintenance.
- **Existing vaults upgrade without replacing custom workflow content.** An
  idempotent setup migration inserts only the missing template field and the
  marked session-ritual check. If a customized workflow no longer has the
  expected anchors, setup preserves it and prints a manual-merge warning.
  Existing project pages are never bulk-stamped with today's date; Doctor
  reports missing/invalid project `updated:` fields for deliberate review.

### Unchanged
- **Git auto-commit remains recording-only.** The claude-obsidian hook still
  stages and commits changed vault paths; it does not parse or rewrite page
  metadata.
- **Vault content and keys are not migrated by security reconciliation.** Plugin
  executable repair preserves settings/custom files, and MCP repair reuses the
  existing REST key.

## [0.2.15] — 2026-07-27

### Added
- **`code-fetch` returns as a reading pass, not a fetcher.** 0.2.13's version
  delegated comprehension to graphify's AST graph — shape without semantics —
  and 0.2.14 withdrew it. This version splits the job correctly: the skill's
  `scripts/code-fetch.sh` does only the mechanical staging (shallow clone for
  git URLs into a persistent temp workdir, local paths read in place; prints an
  inventory — ready frontmatter, layout, language stats, high-signal files,
  largest sources, README), and **the agent reads the code itself** — README,
  build manifests, entry points, public API surface, core modules, tests — then
  writes ONE semantic digest (`source_type: codebase`) to `.raw/code/` with
  fixed sections: Overview, Architecture, API Contract, Key Components,
  Build/Run/Test, Observations & Caveats (with a coverage note on what was read
  vs sampled). The digest carries real signatures and behavior, so the wiki can
  answer architecture and API-contract questions; frontmatter records
  `source_url`/`source_path` + `commit` for re-opening the exact revision.
  **No runtime to install** — `git` (a core dependency) is all the script
  needs, so code-fetch is always available: no optional feature, no
  `setup-features.sh` case, no manifest binary entry (only a `skills[]` entry
  for doctor's manifest-skill audit). Same hardening as the sibling fetchers
  (rejects option-like arguments; `CODE_FETCH_BRANCH` env knob; the `cleanup`
  subcommand refuses to delete anything without the workdir marker it planted).
  `/brain-dump` regains its codebase section (Section 6, later sections
  renumbered as in 0.2.13).

## [0.2.14] — 2026-07-27

### Removed
- **`code-fetch` and the Code optional feature, withdrawn one release after
  0.2.13 shipped them.** The skill, `/code-fetch`, the `scripts/code-fetch.sh`
  helper, the `graphify` binary entry, and the `feature_code()` case in
  `setup-features.sh` are all gone; the feature list is back to three
  (YouTube, Voice, NotebookLM). Two reasons. First, it did not do the job:
  a `graphify` graph carries labels, file paths, and line numbers but no
  bodies, signatures, or docstrings, and its "god nodes" are raw degree
  centrality — on a real repo that ranks logging helpers above architecture.
  The digest describes a codebase's shape, not what it does, how it works, or
  what its API contracts are, which is what codebase ingest was for. Second,
  delivering that required `uv tool install graphifyy` on the user's machine
  from a `defaultEnabled: true` prompt — a real install for an unreal benefit.
  `/brain-dump` returns to its pre-0.2.13 section numbering. Codebase ingest
  will return as a reading pass, not a fetcher; nothing in this release
  replaces it.

## [0.2.13] — 2026-07-27

### Added
- **`code-fetch` — codebases become a source type.** Exactly the yt-fetch shape:
  skill + `scripts/code-fetch.sh` + `/code-fetch` command + manifest entries +
  a `feature_code()` case in `setup-features.sh`. Ingesting a repository
  file-by-file is the anti-pattern this prevents: the script distills a codebase
  (local path or shallow-cloned git URL) into ONE wiki-ingest-ready structural
  digest (`source_type: codebase`) in `.raw/code/` — layout, README excerpt, god
  nodes, surprising connections, import cycles — via
  [graphify](https://github.com/Graphify-Labs/graphify) (Graphify-Labs,
  Apache-2.0; PyPI `graphifyy`). The analysis is fully local
  (`graphify extract --code-only` + `cluster-only --no-label --no-viz`:
  tree-sitter AST only — no LLM call, no API key, no data egress), so the Code
  feature joins YouTube and Voice in the default-yes freebie tier. Clones and
  graph indexes live in temp dirs deleted on exit; only the digest enters the
  vault. Same hardening as the sibling fetchers (rejects option-like arguments;
  `CODE_FETCH_BRANCH` env knob instead of script edits). `/brain-dump` gains
  Section 6 teaching the flow (later sections renumbered).
- **`doctor` audits manifest skills (report-only).** New "Plugin skills
  (manifest audit)" section enumerates `manifest.json → skills[]` (previously
  documentation-only) and verifies each skill dir exists in the newest
  installed plugin cache and has a live `~/.agents/skills` link — catching the
  one gap the stale-link check missed: a hand-deleted symlink or a skill the
  installed plugin version predates. Remedies stay in the report: skills ship
  with the plugin, so re-running the plugin install/update (the `/secondbrain`
  re-run) restores a deleted skill; `setup-harnesses.sh` re-links.

## [0.2.12] — 2026-07-27

### Added
- **`bin/reset-vault.sh` — empty a vault back to nothing, backup first.** Two
  depths: the default *content reset* clears the knowledge (`wiki/`, `.raw/`,
  `.vault-meta/`, attachments, scaffold root files) but keeps the wiring
  (`.obsidian/` + its REST key, git history, harness artifacts), so MCP keeps
  working and the reset lands as a commit; `--scorch` retires the whole vault
  (`mv` aside — nothing is ever deleted) and re-scaffolds fresh at the same
  path, which retires the REST key and therefore requires an MCP re-key via
  `setup-mcp.sh`. Backups are not optional: a verified `tar.gz` always, plus a
  verified git bundle when the vault is a repo, written to `$HOME/vault-backups`
  (override with `TSB_BACKUP_DIR`) before anything destructive runs. Guards
  refuse `$HOME`/`/`, non-vault paths, and a backup dir living inside the vault,
  and warn when Obsidian is holding the vault open.
- **`confirm_phrase()` in `scripts/common.sh`** — typed-phrase acknowledgment
  for destructive actions. Unlike `confirm()`, the user must type the exact
  phrase, so a stray Enter or buffered keystroke can never authorize a vault
  reset. `--yes`/`--dry-run` bypass it; no TTY declines rather than consenting
  on the user's behalf. Ordinary installs stay on `confirm()`/`confirm_yes()`.

### Changed
- **claude-obsidian pin: `testedVersion` 1.9.3 → 1.9.4** — picks up the fork's
  wikilink pipe-escape fix (`obsidian-markdown` no longer emits `\|` inside
  wikilinks). `bin/update.sh` pulls it in on the next run; `precheck` and
  `doctor` stop reporting drift once the machine is on 1.9.4.

## [0.2.11] — 2026-07-27

### Fixed
- **Copilot auto-commit hook now emits valid JSON after creating a commit** —
  suppresses Git's commit summary so the hook response remains exactly `{}`.
- **Existing uncustomized 0.2.10 hook files upgrade automatically** — harness
  setup recognizes the prior shipped hash while preserving customized copies.

## [0.2.10] — 2026-07-15

Copilot CLI silently skips any skill whose SKILL.md `description` exceeds
the Agent Skills spec's 1024-char cap — `brain-dump` (1200 chars) was
invisible there. Claude Code doesn't enforce the cap, so the breach only
surfaced on another harness.

### Fixed
- **`brain-dump` description trimmed to 826 chars** — full prose kept, the
  22-phrase trigger dictionary cut to the strongest, most distinctive
  triggers (Claude Code matches semantically; exhaustive enumeration was
  costing every-session context for marginal recall).

### Added
- **`setup-harnesses.sh` description-length guard** — while exporting
  skills to the cross-vendor dirs it now warns when any linked SKILL.md
  description exceeds 1024 chars, naming the skill Copilot will skip.
  Covers fork skills too (fix fork-side, propose upstream).

## [0.2.9] — 2026-07-15

### Changed
- **In-app plugin update is now the documented route** (README +
  `secondbrain-doctor`): `claude plugin marketplace update` in the
  terminal, then `/plugin` → Manage plugins → update inside Claude Code.
  Field-tested as the path that works on every Claude Code version — the
  in-app manager resolves the plugin from Claude Code's own registry,
  sidestepping the CLI's version-dependent `name` vs `name@marketplace`
  spec split (see 0.2.8). The CLI forms remain documented as the
  scripted/fallback option.

## [0.2.8] — 2026-07-15

`claude plugin update` syntax changed between Claude Code versions: older
CLIs (e.g. 2.1.x) require the full `name@marketplace` spec and fail a bare
name with "Plugin not found"; newer CLIs are the exact opposite (the `@`
form fails with "marketplace not found"). The repo was pinned to the old
syntax, which broke the documented update path on newer CLIs.

### Fixed
- **`plugin_update()` helper in `scripts/common.sh`** — tries the given
  `name@marketplace` spec, then falls back to the bare plugin name.
  `bin/update.sh` (self-update) and `bin/setup-claude-obsidian.sh`
  (fork in-place update) now go through it, so both scripts work on
  either CLI generation.
- **README + `secondbrain-doctor` skill** — the marketplace update
  instructions now lead with the bare-name form and explain the
  CLI-version split ("if one form errors, use the other") instead of
  asserting the `@` spec is required.

## [0.2.7] — 2026-07-15

GitHub Copilot CLI harness parity. Running Copilot in the vault surfaced
the gap: it had to read `wiki/hot.md`, refresh it, and commit by hand —
everything the claude-obsidian plugin hooks automate for Claude Code (and
the `.cursor/` ports automate for Cursor). Copilot CLI supports repo-level
hooks (`.github/hooks/*.json`), so it now gets a full executable port,
not just the `AGENTS.md` prose contract.

### Added
- **Copilot CLI hook port** (`templates/harness/copilot/hooks/`, stamped
  into the vault at `.github/hooks/` by `setup-harnesses.sh`):
  - `wiki-session-start.sh` (sessionStart) — clears stale wiki locks and
    **injects `wiki/hot.md` as `additionalContext`** — Copilot gets the
    hot cache pushed at session start, same as Claude Code (Cursor can't;
    its hooks don't inject context).
  - `wiki-autocommit.sh` (postToolUse) — same auto-commit of `wiki/`,
    `.raw/`, `.vault-meta/` with the same guards (kill switch
    `.vault-meta/auto-commit.disabled`, lock-defer).
  - `wiki-stop-reminder.sh` (agentStop) — blocks the stop once with the
    hot-cache-refresh prompt when `wiki/` changed. Copilot has no
    `loop_limit`, so a per-session `$TMPDIR` sentinel (keyed on the hook's
    `sessionId`) caps it at one reminder per session, and `wiki/hot.md`
    itself is excluded from the changed-file check — no block loop when
    auto-commit is disabled.
- **`doctor` "vault parity artifacts" row** — reports missing stamped
  artifacts (`AGENTS.md`, `.cursor/hooks.json`,
  `.github/hooks/wiki-vault.json`). Vaults set up before a harness port
  existed pick it up by re-running `setup-harnesses.sh` (stamps only what's
  missing; never overwrites).
- **Load-time parity check.** `stamp()` never overwrites, so absent a
  signal, a vault stamped by an older plugin silently misses newer hook
  ports (exactly how the Copilot gap went unnoticed). Now:
  - `setup-harnesses.sh` records `.vault-meta/harness-parity.json`
    (`stampedBy: <version>`); rewritten only when the version changes, so
    idempotent re-runs stay clean.
  - The Copilot `wiki-session-start.sh` compares it against the newest
    installed plugin version (one `ls | sort -V`, folded into the existing
    node call — no extra process, a few ms) and prefixes a one-line
    "re-run /secondbrain" note to the injected context when stale. Any
    failure degrades to "no warning"; startup is never blocked.
  - `doctor`'s parity row now distinguishes missing artifacts / no stamp /
    stale stamp (`stamped by X, Y installed`) / current.
  - `AGENTS.md` gains a **reactive** self-check: if a harness with hook
    automation didn't get `wiki/hot.md` injected at session start, its
    hooks aren't wired — check the files, tell the owner the re-run
    command. Reactive by design: zero tool calls and zero token cost in
    the healthy path (Cursor exempted — its hooks never inject context).

### Changed
- `templates/harness/AGENTS.md` per-harness table gains the Copilot CLI
  row ("nothing manual"); the Git section lists the Copilot auto-commit
  hook as sanctioned automation. Existing vaults keep their stamped
  AGENTS.md (drift is reported, never overwritten) — delete it and re-run
  `setup-harnesses.sh` to adopt the new one if it was never customized.
- `manifest.json → harnesses.note`, README, and the `secondbrain` /
  `secondbrain-doctor` skills mention the Copilot port.

## [0.2.6] — 2026-07-14

Voice memos become a source type. Exactly the yt-fetch shape: skill +
script front door, optional feature, consent-tiered install, brain-dump
section, doctor row.

### Added
- **`voice-fetch` skill** — transcribes local audio (Mac Voice Memos
  `.m4a`, mp3, wav, …) **fully on-device** via WhisperKit
  (`whisperkit-cli`, CoreML/Neural Engine): no cloud, no credentials, no
  data egress, zero AI spend until the ingest itself. Lands
  `source_type: transcript` docs in `.raw/audio/`, then hands off to
  `ingest` — `.raw/`-only writer, like every fetcher. Script hardened the
  same way as yt-fetch (rejects option-looking args, requires a real file
  with a known audio extension); `VOICE_FETCH_MODEL` env pins a model
  without script edits.
- **`voice` optional feature** (`manifest.json`, `setup-features.sh`) —
  the second default-yes freebie alongside YouTube; the honest heads-up
  (first transcription downloads a CoreML model once, can be GBs, local
  thereafter) is printed before the prompt. `precheck`/`doctor` report it
  optional/on-off automatically; off-switch is `brew uninstall
  whisperkit-cli`.
- **`/brain-dump` Section 4 — Ingest a voice memo**: the prompt path, the
  "don't hand audio straight to ingest" warning, the zero-install
  Sequoia+ Voice Memos transcript alternative, and the `whisperkit-cli`
  terminal fallback. Later sections renumber (+1 from old §4 onward:
  maintenance §9→§10, features §10→§11, second machine §11→§12,
  where-to-go §12→§13); all in-repo references swept.
- **Short forms are first-class**: `transcribe <path>`, `ingest <path>.m4a`,
  and the new **`/voice-fetch` command** all route to the skill — no long
  sentence required.
- **Audio inside `.raw/` is an anti-pattern, with cleanup**: the transcript
  is the raw source of record (the defuddle precedent); `.raw/` is
  git-committed + synced and git never forgets a blob. Drop-in audio is
  supported once — transcribe, ingest — then voice-fetch **always offers**
  to move the original out of the vault or delete it (confirm-gated,
  user's call). `doctor` gains an "audio in .raw/ (anti-pattern)" row that
  flags any audio living under `.raw/` until it's gone.
- **Offered model warm-up in setup** (`feature_voice`): after the binary
  installs, a default-yes confirm transcribes a 1-second generated clip —
  downloading the CoreML model now (~a minute) and proving the pipeline
  end-to-end. Skipped or offline? warn-not-fail; the first real
  transcription downloads instead. Idempotent (cached model → skip).

## [0.2.5] — 2026-07-14

The maintenance release. Split by the repo's own seam — read-only reporting
here, reconciling mutations in the claude-obsidian fork (v1.9.3, pinned via
`manifest.json testedVersion`).

### Added
- **`doctor` — "Wiki maintenance" section** (report-only, like every doctor
  row): **orphaned provenance** (source pages whose `raw_file:`/`sources:`
  pointer names a deleted or moved `.raw/` file — silent rot nothing else
  surfaces between lint runs), **`.raw/` pile-up** (inbox files never
  recorded in `.raw/.manifest.json` — pending work, not clutter), **aging
  pages** (`updated:` past 90 days; `evergreen`/`archived`/`retracted` and
  meta/fold/archive paths exempt), and **archive tiers** (informational
  presence of `.archive/` and `wiki/archives/`). Every remedy routes to the
  fork's content skills or `/brain-dump` §9 — doctor never mutates content.
- **`/brain-dump` §9 rebuilt as a maintenance topic menu** (numbering
  unchanged; §10 stays the feature-toggle reference): 9a freshness (lint's
  Staleness Aging + stale claims, four refresh paths), 9b bad sources
  (contradiction model + the retraction flow), 9c `.raw/` inbox (never
  hand-delete — archive so provenance follows the file), 9d safe page
  deletion (blast radius first; `log.md` history never scrubbed), 9e
  archiving (warm in-vault tiers + the **passive archive vault** rule:
  never install Local REST API there — the live vault's MCP owns port
  27124), 9f the once-over cadence (lint / fold / doctor).
- **`secondbrain-doctor` skill** — workflow step for the new maintenance
  rows: content decisions have no auto-repair; route to `lint the wiki`,
  ingest/archive prompts, or `/brain-dump` §9.
- **`/brain-dump` §11 — Second machine & sync** ("Where to go next" moves
  to §12; §10 doesn't move): clone the vault remote, idempotent
  `/secondbrain` with a per-machine REST key, then Shell-only
  pull-before/push-after under the single-writer rule — with the token
  economics called out explicitly (sync costs zero AI; batch ingests;
  cheap models for wiki work; `hot.md`'s ~500-token session start pays on
  both machines).

### Changed
- `manifest.json` claude-obsidian pin: `testedVersion` 1.9.2 → **1.9.3**
  (the fork's maintenance suite: `wiki-delete`, `wiki-archive`, source
  retraction, lint checks for orphaned provenance + staleness aging).
  Fork-posture note updated: fixes **plus maintenance additions proposed
  upstream as candidate PRs** — no silent divergence.

## [0.2.4] — 2026-07-13

### Added
- **`bin/disarm-dragonscale.sh` — turns off claude-obsidian's silently
  self-arming DragonScale addressing.** DragonScale Mechanism 2 is
  feature-detected from files *inside the vault*: an executable
  `scripts/allocate-address.sh` plus a `.vault-meta/` dir (which
  techtrip-secondbrain creates for its own mode/transport state) arms it, and
  every ingest then assigns `address:` frontmatter from a monotonic counter in
  `.vault-meta/address-counter.txt`. That counter is guarded by machine-local
  `flock` only — duplicate-address and merge-conflict bait under this
  project's two-machine git model, and DragonScale is out of scope here (see
  README). The disarmer removes only the arming files (allocator script,
  counter, `tiling-thresholds.json`, `legacy-pages.txt`) behind a
  **default-no** confirm with a backup to
  `~/.config/techtrip-secondbrain/dragonscale-backups/`; existing `address:`
  fields, the tiling/boundary diagnostic scripts, `.raw/.manifest.json`, and
  the plugin cache are never touched. Vaults that want DragonScale just
  answer no; re-arm any time via claude-obsidian's `setup-dragonscale.sh`.
  - `doctor` gained a report-only **"DragonScale addressing"** section with
    three states: armed / off-but-stale-state-files / not armed.
  - `bin/update.sh` runs the disarm check right after the permission prune
    (new step 6; later steps renumbered) — it no-ops green on unarmed vaults.
- **`bin/prune-permissions.sh` — cleans up permission rules stranded by plugin
  updates.** Claude Code saves approved rules into `settings.local.json` with
  the versioned plugin-cache path baked in
  (`…/plugins/cache/<marketplace>/<plugin>/<version>/…`); every plugin update
  moves that root, leaving dead rules that can never match again — the user
  gets re-prompted and Claude's built-in `/doctor` flags them as invalid
  (found via exactly that report on a second machine). The pruner removes
  **only** provably dead rules — the version dir is missing or superseded by a
  newer installed version — so a removal can only ever cause a one-time
  re-prompt, never grant anything. It covers `~/.claude/settings.local.json`
  and `<vault>/.claude/settings.local.json`, backs each file up to
  `~/.config/techtrip-secondbrain/permission-backups/` before editing
  (atomic tmp+rename write), and is confirm-gated, idempotent, and
  `--dry-run`/`--yes` aware. Glob rules (`…/cache/**`) are never touched.
  - `doctor` gained a report-only **"Permission rules (settings.local.json)"**
    section: a dead-rule count per file with the pruner as the remediation
    arrow. Detection lives in `scripts/common.sh` (`stale_permission_rules`)
    so doctor and pruner can never disagree.
  - `bin/update.sh` offers the prune right after the plugin updates that cause
    the staleness (new step 5; later steps renumbered).
  - The `secondbrain-doctor` skill routes the repair (runs the pruner
    in-session for marketplace installs and explains the re-approval story).

## [0.2.3] — 2026-07-13

### Added
- **`/new-idea` — greenfield origination-project scaffolder** (ported from the
  author's vault, where it proved itself in daily use). The generative
  *front-half* of the pipeline: where ingest distills an existing source,
  origination starts from an idea — *you are the source*. The skill stamps
  `wiki/projects/<slug>/` (project tracker, thesis workbench, open-questions
  backlog, append-only ADR-style `decisions.md`, spec-as-graduation-gate) from a
  template, fills `{{title}}`/`{{date}}` (node-based — no new runtime deps),
  seeds the working claim, and leaves the graph updates (`index.md`/`log.md`
  registration) to the agent — same single-mutation-path discipline as
  `yt-fetch`/`wiki-ingest`. Graduation feeds the outputs back through the normal
  ingest loop, keeping origination inside the LLM-wiki model rather than beside it.
  - **Vault artifacts ship with the plugin** (`assets/vault/`):
    `wiki/meta/origination-workflow.md` (the Frame → Mull → Decide → Reconcile →
    Log → Graduate loop) + the five project templates.
    `bin/setup-vault.sh` seeds them (`cp -n` — never clobbers user edits), and
    the skill self-seeds the templates on pre-existing vaults.
  - **`doctor` gained a report-only "Origination projects" section**: flags an
    `active` project untouched for 30+ days (*stale — graduate or archive*) and
    a project folder never registered in `wiki/index.md` (*unindexed*). Advisory
    only — content decisions are the user's; the `secondbrain-doctor` skill
    offers help but never auto-mutates. Lives here (not in claude-obsidian's
    `wiki-lint`) because the fork policy is bug-fixes-only, no feature divergence.
  - `/brain-dump` gained **Section 6 — Start a new idea (origination)**; former
    Sections 6–10 renumbered to 7–11 (the optional-features standing reference
    is now **Section 10**, was §9).

### Fixed (security + robustness hardening — full-repo review)
- **`repair-mcp.sh`'s re-register repair actually repairs now.** It rebuilt
  child flags with `${TSB_DRY_RUN:+--dry-run}` — but the var is always set
  (`"0"`/`"1"`), so `:+` appended `--dry-run` unconditionally and the
  `setup-mcp.sh` call was a permanent no-op. Flags are exported; the child just
  inherits them.
- **Manifest command strings are no longer executed through a shell.**
  `setup-deps.sh` / `setup-features.sh` ran manifest `install`/`probe`/`login`
  strings via `bash -c` — an arbitrary-code channel for anyone who could edit
  `manifest.json`. New `manifest_argv` helper splits them into fixed argv with
  no shell interpretation, rejects metacharacters, and allowlists the leading
  tool (`brew`/`uv`/`notebooklm`).
- **Community-plugin installs are validated end-to-end.**
  `install-obsidian-plugin.sh` now whitelists the shape of plugin id / repo /
  tag (they become path + URL segments), downloads into a staging dir and
  verifies **all** sha256 hashes before anything moves into the live
  `.obsidian/plugins/` dir (no partial installs, no unverified `main.js` ever
  loadable), and **hard-fails** a manifest-listed plugin with a missing hash
  (previously warn-and-install, which silently bypassed the supply-chain
  guard). `pin-obsidian-plugins.sh` validates the tag it gets from the GitHub
  API before building download URLs from it.
- **No-TTY prompts no longer consent on the user's behalf.** `confirm_yes`
  treated a failed `/dev/tty` read as Enter (= yes), so a headless run could
  auto-accept installs the consent tiering says need a human. Both `confirm`
  and `confirm_yes` now decline with a warning when there is no TTY (pass
  `--yes` to auto-confirm deliberately).
- **Secrets stay off argv and out of dry-run transcripts.** `run`'s dry-run
  echo redacts `KEY=`/`TOKEN=`/`SECRET=`/`PASSWORD=` values (previously
  `setup-mcp.sh --dry-run` printed the real REST key); the doctor/repair curl
  probes pass the bearer key via `--config` process substitution instead of
  argv; `setup-mcp.sh` hands the new key to node via env, not argv.
- **`yt-fetch` hardened against option smuggling and frontmatter injection.**
  The URL must be http(s) and is passed to `yt-dlp` after `--` (a dash-prefixed
  "URL" from a prompt-injected page can no longer become `--exec`);
  `yt_emit.py` validates + JSON-escapes `webpage_url` before emitting YAML
  (title/author already were).
- **Sturdier plumbing in `common.sh`:** `parse_common_flags` supports `--`;
  the documented idiom is now `set -- ${TSB_ARGS[@]+"${TSB_ARGS[@]}"}` (the
  old `"${TSB_ARGS[@]:-}"` injected a phantom empty positional — all 11 call
  sites updated); `manifest_get` dies cleanly on unreadable/invalid JSON;
  `load_vault_path` rejects a corrupted state file (must be one absolute path).
- **Anchored presence checks.** `claude mcp list` greps anchor to the
  `name:` column and `claude plugin list` greps are fixed-string; doctor reads
  `community-plugins.json` membership via node (JSON, not substring grep) and
  sanitizes the remote version string it prints.
- **`new-idea.sh`:** the seeded claim is inserted via a function replacement so
  a claim containing `$&`/`$'` can't corrupt the thesis.

### Changed
- `hooks/hooks.json` is now the bare schema-valid `{ "hooks": {} }` (the design
  note moved to `hooks/README.md`, which already carried it).
- `manifest.json`: `skills` now lists `secondbrain` + `secondbrain-doctor`
  (completeness); the MCP note documents the process-wide blast radius of
  `NODE_TLS_REJECT_UNAUTHORIZED=0` and why it's acceptable here
  (localhost-only server).
- Docs de-drifted: `yt-fetch` SKILL no longer tells users to edit the cached
  script (cookies via `YT_FETCH_COOKIES_BROWSER`, correct `--sub-lang` list);
  skill examples drop hardcoded `.claude/skills/` paths (wrong for marketplace
  installs); secondbrain references stop listing `yt-dlp` as a required dep
  (it's the consent-gated youtube feature); `list-to-table` attribution fixed
  to `kepano/list-to-table`; AGENTS.md's release rule names the real version
  field (`.claude-plugin/plugin.json`, not `manifest.json`).

## [0.2.2] — 2026-07-13

### Fixed
- **Marketplace installs never got cross-harness links created or re-pointed.**
  `setup-harnesses.sh` was only invoked by `bin/update.sh` — a script marketplace
  users don't have — so the documented `/secondbrain` setup/update flow skipped it
  entirely: Cursor/Codex symlinks were never created at setup, and after a
  `claude plugin update` any existing links kept serving the old cached version.
  Self-healing, doctor-first fix:
  - The `secondbrain` skill and command gained a **harnesses step** (after optional
    features, before doctor) — a `/secondbrain` re-run after a plugin update now
    re-points the links, which is the marketplace users' update path.
  - `bin/doctor.sh` gained a report-only **"Cross-harness skill links"** section:
    `off` when never set up (informational), **stale** when a link's cache target
    was pruned or a newer plugin version is installed.
  - The `secondbrain-doctor` skill self-heals a stale row in-session by running
    `setup-harnesses.sh` and re-checking.

### Changed
- **`bin/*.sh` is now consistently marked as the git-clone door.** README, the
  skills, and doctor's output footer all route marketplace installs to the skills
  (`/secondbrain`, `/secondbrain-doctor`) instead of bash commands — a marketplace
  install has no repo to run `bin/` from, so the skills are its only interface.
- **README explains the two-step marketplace update** (`marketplace update`
  refreshes only the catalog clone; `claude plugin update` is what copies the new
  version into the cache and re-points the registry pin) and notes the updater
  compares manifest versions, not file contents. AGENTS.md gained the matching
  convention: every release that changes shipped files must bump the plugin
  manifest's `version`, or installed machines stay on the old cached snapshot.

### Added
- **`doctor` now reports update availability** for both plugins: the installed
  cache version vs the `version` in `.claude-plugin/plugin.json` on each repo's
  `main` (one short `curl` per plugin; offline skips the check, never fails it).
  Combined with the periodic-doctor habit, users now *hear about* new releases
  instead of having to think to check. The `secondbrain-doctor` skill routes the
  update by install path (marketplace → `claude plugin update` + `/secondbrain`
  re-run; clone → `git pull` + `bin/update.sh`).

## [0.2.1] — 2026-07-13

### Added
- `/brain-dump` gained **Section 5 — Research a topic (autoresearch)**: teaches
  that `/autoresearch` takes a *topic, not a source*, shows a standalone research
  prompt, and the two-step "research a source" pattern (ingest the source first,
  then autoresearch the topic it raised, so the researched pages cross-link to it).
  Sections 5–9 renumbered to 6–10; the optional-features standing reference is now
  **Section 9** (was §8). Doc-only release — no script, manifest, or setup changes;
  delivered to every harness by the normal update path (`bin/update.sh` re-runs
  `setup-harnesses.sh`, whose `ln -sfn` re-points the Cursor/Codex/`~/.agents`
  skill symlinks at the new plugin version).

## [0.2.0] — 2026-07-11

### Fixed
- **`bin/update.sh` never actually updated either plugin.**
  `claude plugin update <name>` fails with "Plugin not found" unless given the
  full `name@marketplace` spec — the failure was masked by the script's
  continue-on-warn. update.sh now reads the exact spec off `claude plugin list`.
  Likewise, `setup-claude-obsidian.sh` treated "already on the fork" as done and
  exited without checking for a newer version; it now offers a confirm-gated
  in-place `claude plugin update` of the fork slug.

### Added
- **Stale upstream-marketplace cleanup.** After migrating to the fork (or on any
  later run once already on it), `setup-claude-obsidian.sh` detects the upstream
  `agricidaniel-claude-obsidian` marketplace registration lingering with no
  plugin installed from it and offers a confirm-gated
  `claude plugin marketplace remove` — preventing a future bare
  `claude plugin install claude-obsidian` from resolving to upstream's broken
  build. Never removes a marketplace that still serves an installed plugin.

### Removed
- **Syncthing support dropped entirely — git is the only sync path.** The optional
  feature, its `setup-features.sh` branch, the doctor row, and the
  primary/secondary two-machine model are gone; a second machine is now a plain
  `git clone` with pull-before / push-after under the single-writer rule.
  `bin/setup-sync.sh` is git-only; if the vault still has the `.stignore` an
  earlier release wrote, it offers a confirm-gated removal of that file only —
  the Syncthing install itself is external software the user may rely on for
  other purposes, so it is never stopped or uninstalled (the script prints the
  manual commands instead). Rationale: a background network daemon,
  per-device pairing, and `.sync-conflict` copies were standing complexity that
  real-time mirroring doesn't earn in a single-writer workflow — and it forced a
  shared REST API key across machines, which git-only removes.

### Changed
- **Optional features are now asked inline during setup, with tiered consent.**
  `/secondbrain` no longer defers features to "run `setup-features.sh` later" — it
  asks about each one during setup and drives `bin/setup-features.sh <vault>
  <feature>` per answer. The tiers (declared in `manifest.json → optionalFeatures`):
  - **YouTube (`yt-dlp`)** — `defaultEnabled: true`: a harmless passive CLI (no
    daemon, no credentials, no data egress), so its prompt defaults to **yes**
    (new `confirm_yes()` in `scripts/common.sh`; Enter installs, `n` skips).
  - **NotebookLM** — explicit opt-in with a `consentNote` printed before a
    default-no confirm (data egress to Google + interactive OAuth).
- `/brain-dump` gained **Section 8 — Optional features on/off**: the standing,
  re-runnable reference for checking (`/secondbrain-doctor`), enabling
  (`/secondbrain`), and disabling (`brew`/`uv` uninstall) each feature; the tour now
  reminds users up front and at close that it exists for exactly this.

## [0.1.0] — unreleased

Initial MVP: bootstrap a generic, out-of-the-box LLM Wiki second brain on macOS.

### Added
- Claude Code plugin packaging (`.claude-plugin/plugin.json` + `marketplace.json`).
- `manifest.json` — single source of truth for binaries, apps, plugins, MCP server,
  and skills.
- `bin/` interactive, idempotent setup scripts: `precheck`, `setup-deps`,
  `setup-obsidian`, `setup-claude-obsidian`, `setup-vault`, `setup-mcp`, `setup-sync`,
  `doctor`. All support `--dry-run` and `--yes`.
- `scripts/common.sh` (logging, confirm gate, dry-run, manifest reader, vault-path
  state) and `scripts/install-obsidian-plugin.sh` (GitHub-release plugin installer).
- `secondbrain` orchestrator skill + `/secondbrain` command + phase reference docs.
- Ported `yt-fetch` and `notebooklm-ingest` source skills.
- Generic starter canvas; git + optional Syncthing sync setup.

### Notes
- Bootstraps and depends on `claude-obsidian` (AgriciDaniel), pulled from its own
  marketplace at install time — never vendored.
- macOS only; produces a generic empty scaffold (no personal content).
