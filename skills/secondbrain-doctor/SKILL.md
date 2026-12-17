---
name: secondbrain-doctor
description: >
  Integrity check + repair for a techtrip-secondbrain LLM Wiki. Verifies the whole
  stack (vault scaffold, community plugins, MCP key handshake, claude-obsidian plugin)
  and diagnoses/repairs Obsidian MCP connectivity — especially the "obsidian MCP
  registered globally but fails to connect" failure. Safe to run anytime. The
  `secondbrain` setup skill defers to this for its post-build checkout. Triggers on:
  "/secondbrain-doctor", "check my second brain", "integrity check", "repair mcp",
  "obsidian mcp won't connect", "mcp not connecting", "verify my wiki setup",
  "post build checkout", "health check the vault".
allowed-tools: Read Bash
---

# secondbrain-doctor: integrity check + MCP repair

You verify a techtrip-secondbrain vault end-to-end and repair the most common
breakage — a registered-but-unreachable Obsidian MCP server. Runnable **anytime**,
not just at install. The `secondbrain` setup skill calls you for its final checkout.

Three scripts back this skill:

- **`bin/doctor.sh <vault>`** — read-only health table: `wiki/` tree, **origination
  projects** (stale/unindexed rows under `wiki/projects/` — advisory, see below),
  **wiki maintenance** (orphaned `.raw` provenance, never-ingested inbox files,
  aging pages, archive tiers — advisory, see below),
  each community plugin (files present + enabled + state against its pin, see
  "Community-plugin versions" below), the
  REST-API-key ↔ MCP-env-key match, REST config mode/Git exposure, the
  `claude-obsidian` plugin, the pinned `obsidian` MCP registration, **update
  availability** for both plugins (installed cache version vs the repo's `main`;
  offline skips the check), the cross-harness skill links (Cursor/Copilot/Codex —
  stale after a plugin update if `setup-harnesses.sh` wasn't re-run) plus the
  vault parity artifacts (`AGENTS.md`, `.cursor/`, `.github/hooks/` — missing on
  vaults set up before a template existed, or stale when
  `.vault-meta/harness-parity.json` records an older stamping version than the
  installed plugin), **permission
  rules** (dead plugin-cache rules in `settings.local.json` — see below), and a
  live REST probe.
- **`bin/repair-mcp.sh <vault>`** — deeper MCP diagnosis + **interactive repair**:
  uvx present, registered, key match, port 27124 listening, authenticated probe;
  then offers fixes (install uv, re-register with the correct key, open Obsidian +
  enable Local REST API, or advise a Claude reload). Registration repair keeps
  the vault key and rolls Claude config back if the pinned add fails.
- **`bin/prune-permissions.sh <vault>`** — confirm-gated cleanup of
  `~/.claude/settings.local.json` and `<vault>/.claude/settings.local.json`:
  removes permission rules that embed a plugin-cache version path that is gone
  or superseded (every plugin update strands them; Claude's built-in `/doctor`
  reports them as invalid). Backs each file up to
  `~/.config/techtrip-secondbrain/permission-backups/` first and removes
  **only** provably dead rules — never anything that can still match.
`doctor.sh` also reports a **"SessionStart hooks valid"** row: claude-obsidian ≤1.9.2
ships a `type:"prompt"` hook under `SessionStart`, which Claude Code supports only for
`command`/`mcp_tool` — a harmless startup validation warning on stricter clients. This
is **report-only**: secondbrain never patches claude-obsidian's files (see AGENTS.md),
so the fix is upstream, not here.


## Community-plugin versions

The manifest pin is what a fresh install gets. After that, Obsidian's own updater
and the user own each plugin's version. Read the doctor's plugin rows this way:

| Row | Meaning | What to do |
|-----|---------|------------|
| `ok (hashes pinned)` | exactly the pinned release | nothing |
| `ok vX (newer than pin vY, updated in Obsidian)` | the user updated it | nothing; this is healthy, not drift |
| `check vX is older than pin vY` | behind the tested release | offer the upgrade (`bin/setup-vault.sh` asks per plugin) |
| `check vX files differ from the pinned vY release` | same version, altered or corrupt files | say which files, offer the verified reinstall |
| `check (files:0 …)` / `(enabled:0)` | missing or disabled | offer `bin/setup-vault.sh`, or enabling it in Obsidian |

Rules:

- **Never downgrade a plugin to clear a row.** Nothing in the setup or update flow
  does, and `--yes` does not imply it. A downgrade exists only as
  `scripts/install-obsidian-plugin.sh <vault> <id> <repo> <tag> --downgrade`, run
  for one plugin, and only when the user asks for it by name after you have shown
  the from and to versions and said that settings written by the newer version
  may not load in the older one.
- Before any step that replaces an installed plugin's files (upgrade or verified
  reinstall), tell the user the plugin, the installed version and the version it
  would become, and let them decide.
- A newer plugin that breaks something is judged by function, not by its hash:
  the MCP key handshake and the live REST probe are the checks that matter for
  `obsidian-local-rest-api`.

## Workflow

1. Resolve the vault path (arg, or the saved path from setup, or ask; default
   `~/LLM-Wiki`).
2. Run `bash bin/doctor.sh <vault>` and summarize the table.
3. If anything MCP-related is red — or the user says the `obsidian` server "won't
   connect" — run `bash bin/repair-mcp.sh <vault>` and walk the interactive repairs,
   explaining each before confirming. Never pass `--yes` unless asked.
4. Re-run `bin/repair-mcp.sh <vault>` after repairs to confirm it goes green.
5. If a **"Plugin updates"** row shows a newer version available, tell the user and
   offer the right path for their install: **marketplace** —
   `claude plugin marketplace update` in the terminal, then update the plugin
   **from inside Claude Code** (`/plugin` → Manage plugins → update
   `techtrip-secondbrain`) — the in-app manager works on every Claude Code
   version, whereas the CLI's `claude plugin update` wants the bare name
   (`techtrip-secondbrain`) on newer CLIs but the full
   `techtrip-secondbrain@TechTrip-AI-plugins` spec on older ones (e.g.
   2.1.x); if one CLI form errors "not found", use the other or the in-app
   route. Restart/reload Claude Code, then
   re-run `/secondbrain`; **git clone** — `git pull` + `bash bin/update.sh <vault>`.
   Never update `claude-obsidian` directly — the orchestrator owns its lifecycle.
   An "offline?" row just means the check couldn't reach GitHub — not an error.
6. If a **"Cross-harness skill links"** row reads stale, self-heal it in-session:
   run `bash bin/setup-harnesses.sh <vault>` (idempotent; its `ln -sfn` re-points
   the links at the newest installed plugin version) and re-run `doctor.sh` to
   confirm. This is the expected state after a `claude plugin update` that wasn't
   followed by a `/secondbrain` re-run — say so, no alarm needed. An `off` row
   just means cross-harness links were never set up (Claude Code doesn't need
   them); offer the same script, don't push it. Same for a **"vault parity
   artifacts"** row reporting missing files — `setup-harnesses.sh` stamps any
   that don't exist (it never overwrites ones that do), so older vaults pick up
   newly added harness ports (e.g. the Copilot CLI `.github/hooks/`) by
   re-running it.
7. If a **"Permission rules (settings.local.json)"** row is flagged, run
   `bash bin/prune-permissions.sh <vault>` and walk its confirm. Explain what
   happened: those rules were approved against an older plugin version's cache
   path, so they can never match again — removing them only stops the noise
   (the user re-approves current commands once, and a fresh rule is saved
   against the new version). A backup is kept; never edit the JSON by hand.
8. If an **"Origination projects"** row is flagged, there is **no auto-repair** —
   these are content decisions, not stack breakage. **stale** means the project is
   `status: active` but nothing in its folder was touched in 30+ days: remind the
   user of the rule from the origination workflow — *graduate or archive, don't
   hoard open projects* — and offer to help with either (promote hardened concepts
   / ingest the outputs and archive the folder, or set `status:` to something
   other than `active` if it's deliberately parked). **not in wiki/index.md**
   means the post-scaffold registration step was skipped: offer to add the
   `## Active projects` bullet per the `new-idea` skill. **metadata incomplete**
   means one of the five canonical project files is missing, has no valid
   `updated: YYYY-MM-DD`, or `project.md`'s `outcome:` still carries the
   scaffold's `<...>` placeholder; offer to add/bump `updated:` when that page
   is next meaningfully reviewed, and for a placeholder outcome ask the user
   what 'done' looks like and set it in their words — never invent it. Never
   bulk-stamp untouched pages with today's date, because that would make
   freshness metadata lie. Never mutate the vault without the user's go-ahead.
9. If a **"Wiki maintenance"** row is flagged, there is likewise **no auto-repair** —
   these are content signals, and the tools that act on them are claude-obsidian's
   skills, not doctor's scripts. Route by row:
   - **orphaned provenance** — a source page's `raw_file:`/`sources:` pointer names
     a `.raw/` file that was deleted or moved by hand. Offer `lint the wiki` for the
     full list; the fix is restoring the file, repointing the path (if it was moved
     to `.archive/`), or accepting the provenance loss knowingly.
   - **.raw/ inbox** — files that landed in `.raw/` but were never ingested. That's
     pending work, not clutter: offer `ingest <file>`, or a deliberate archive via
     the wiki-archive skill. Never suggest deleting raw files.
   - **aging pages** — pages untouched past the staleness threshold. Offer
     `lint the wiki` (its Staleness Aging section groups them by status) and the
     refresh paths: re-ingest a newer source, edit + bump `updated:`, promote to
     `evergreen`, or archive.
   - **audio in .raw/ (anti-pattern)** — audio files living under `.raw/`, even
     already-transcribed ones. `.raw/` is git-committed + synced and git never
     forgets a blob; the transcript is the raw source of record. Route to the
     voice-fetch cleanup flow: transcribe if not yet done, then offer to move the
     original out of the vault or delete it (confirm-gated, user's call).
   - **archive tiers** — purely informational (present / not created yet); nothing
     to do.
   `/brain-dump` Section 10 is the standing tutorial for all of these — point the
   user there if they want the full maintenance walkthrough.
10. If the "SessionStart hooks valid" row is red (or the user reports a
   `SessionStart::startup hook` error at launch), explain it is an upstream
   claude-obsidian bug (≤1.9.2 ships a `type:"prompt"` hook under SessionStart,
   which supports only `command`/`mcp_tool`). secondbrain does **not** patch
   claude-obsidian's files — advise the user to `claude plugin update` once the
   upstream fix ships. The warning is harmless: a sibling `command` hook still
   restores the hot cache, so nothing is actually lost meanwhile.

## Reading the "registered but fails to connect" case

This almost always means one of:

- **Obsidian isn't running / Local REST API is disabled** → nothing on port 27124.
  Fix: open the vault in Obsidian, enable the plugin. (The server only lives while
  Obsidian is open.)
- **Key mismatch** — the registration's `OBSIDIAN_API_KEY` no longer matches the
  vault's `data.json` `apiKey` (rotated key, or a fresh vault). Fix: re-register
  (`repair-mcp.sh` does `claude mcp remove` + `setup-mcp.sh`).
- **Stale connection** — registered, keys match, port up, but tools still fail. Fix:
  fully reload/restart Claude Code; a dead MCP session won't reconnect on its own.
- **Missing `uvx`** — the server can't launch. Fix: `brew install uv`.

See `../secondbrain/references/mcp.md` for the key-handshake details.

## Notes

- **Never tell the user to run `bin/*.sh` themselves unless they cloned the git
  repo.** Doctor's remediation arrows (`→ bin/setup-mcp.sh` etc.) name the script
  that fixes a row — for marketplace installs those scripts live in the plugin
  cache with no repo to run them from, so **you** run them in-session (you're
  executing from the plugin root) or route the user to `/secondbrain` /
  `/secondbrain-doctor`. Only a user who cloned the repo gets a bash command.

- Report-only `doctor.sh` never mutates the vault or machine config; its one
  write is its own state stamp
  (`~/.config/techtrip-secondbrain/last-doctor-run`). The plugin's SessionStart
  hook (`hooks/doctor-reminder.sh`) reads that stamp and, when the last run is
  14+ days old, asks the agent to **offer** a re-run — in-vault sessions only,
  one reminder per 3 days, and only ever an offer: ask once, respect a no.
  Kill switch: `touch ~/.config/techtrip-secondbrain/doctor-reminder.disabled`.
  `repair-mcp.sh` and
  `prune-permissions.sh` are confirm-gated and support `--dry-run`.
- **Runs entirely in-session.** `doctor.sh` is read-only and safe to auto-run (including
  automatically when the setup skill hits an error), and `repair-mcp.sh`'s confirm
  prompts can be walked inline — the user never needs to exit and re-enter Claude Code to
  diagnose or repair. The one thing that *does* require a reload is a fresh MCP
  re-registration: its probe only flips green after Claude reloads.
- A newly (re)registered MCP server only becomes callable after a Claude reload — say
  so explicitly so the user isn't confused by a still-red probe immediately after.
