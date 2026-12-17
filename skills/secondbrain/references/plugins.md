# reference: community plugins + vault scaffold

## Vault scaffold (`bin/setup-vault.sh`)

1. Resolves the vault path (arg → saved state → default `~/LLM-Wiki`) and creates it.
2. Delegates the **base scaffold** to `claude-obsidian`'s own
   `bin/setup-vault.sh` (found in its plugin cache). That writes `.obsidian/`
   config (`graph.json`, `app.json`, `appearance.json`), creates the `wiki/` tree +
   `_templates/` + `.raw/`. If the plugin isn't installed yet, we create a minimal
   `wiki/` tree ourselves and warn — install `claude-obsidian` first for the full
   scaffold + hooks.
3. Installs the community plugins.
4. Seeds our own empty starter canvas (never AgriciDaniel content).

## Community-plugin install mechanism (`scripts/install-obsidian-plugin.sh`)

Obsidian has **no official plugin CLI**, so we install plugins the same way
`TechTrip.AI/.claude/settings.local.json` already does: download `manifest.json`,
`main.js`, and (optional) `styles.css` from the plugin's GitHub **release** into
`<vault>/.obsidian/plugins/<id>/`, then add `<id>` to
`.obsidian/community-plugins.json`. The pin (tag + `sha256` per asset) is what a
fresh install gets; it is not a state the vault is held to, because Obsidian's
updater and the user own a plugin's version once it is installed:

| Installed plugin | What the installer does |
|------------------|-------------------------|
| absent or incomplete | installs the pinned, hash-verified release |
| matches the pin | nothing (a true no-op) |
| newer than the pin | nothing; left as is. A downgrade needs the explicit `--downgrade` flag and `--yes` never implies it |
| older than the pin | asks before upgrading to the pin |
| same version, files differ | asks before reinstalling the verified release |

Any replacement downloads and verifies the complete pinned release before a
same-filesystem swap; `data.json` and unknown custom files are preserved, and any
failed download/swap restores the prior directory. A custom plugin not in
the manifest requires the explicit `--allow-unverified` flag.

Plugins from `manifest.json.obsidianPlugins`:

| id | repo | why |
|----|------|-----|
| `obsidian-local-rest-api` | coddingtonbear/obsidian-local-rest-api | **required** — the MCP server talks to this |
| `obsidian-excalidraw-plugin` | zsviczian/obsidian-excalidraw-plugin | drawing/canvas; ~8MB main.js pulled from release |
| `dataview` | blacksmithgu/obsidian-dataview | queries/dashboards |
| `templater-obsidian` | SilentVoid13/Templater | note templates |
| `calendar` | liamcain/obsidian-calendar-plugin | daily-note calendar |
| `obsidian-banners` | noatpad/obsidian-banners | header images |
| `obsidian-memos` | Quorafind/Obsidian-Memos | quick capture |
| `list-to-table` | kepano/list-to-table | list→table |

`pocket-sync` is intentionally excluded (personal integration). Add/remove plugins by
editing `manifest.json` — the scaffold loops over whatever is listed.

Community plugins land **disabled until trusted**: on first launch Obsidian asks the
user to turn on community plugins. That's expected and can't be scripted away.
